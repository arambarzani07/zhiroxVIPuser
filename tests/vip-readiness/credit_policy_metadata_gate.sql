-- ZHIROX VIP User debt-credit release gate. Catalog inspection only.
-- This SELECT neither makes API calls nor reads customer, profile, debt or payment rows.
with
role_ids as (
  select
    (select oid from pg_catalog.pg_roles where rolname = 'authenticated') as auth_oid,
    (select oid from pg_catalog.pg_roles where rolname = 'anon') as anon_oid
),
expected_functions(check_id, signature, arg_names, result_type, definer, acl_mode) as (
  values
  ('rpc.evaluate_customer_credit_policy',
    'public.evaluate_customer_credit_policy(uuid,numeric,numeric)',
    array['p_customer_id','p_debt_amount','p_projected_balance']::text[], 'jsonb', false, 'app'),
  ('rpc.consume_credit_approval',
    'public.consume_credit_approval(uuid)', array['p_request_id']::text[], 'boolean', false, 'app'),
  ('dependency.get_customer_effective_balance',
    'public.get_customer_effective_balance(uuid)', array['p_customer_id']::text[], 'numeric', null, 'app_baseline'),
  ('private.require_tenant_customer',
    'private.require_tenant_customer(uuid)', array['p_customer_id']::text[], 'uuid', false, 'private_app'),
  ('private.enforce_advanced_customer_credit_policy',
    'private.enforce_advanced_customer_credit_policy()', array[]::text[], 'trigger', true, 'trigger'),
  ('dependency.current_admin_id',
    'private.current_admin_id()', array[]::text[], 'uuid', null, 'app_baseline')
),
function_results as (
  select f.check_id,
    case
      when p.oid is null then 'missing'
      when p.prokind <> 'f' or p.proretset
        or pg_catalog.format_type(p.prorettype,null) <> f.result_type
        or coalesce(p.proargnames,array[]::text[]) <> f.arg_names
        or p.proargmodes is not null or p.provariadic <> 0
        or (f.definer is not null and p.prosecdef <> f.definer)
        then 'wrong_signature_or_security_mode'
      when f.acl_mode <> 'app_baseline' and
        not ('search_path=""' = any(coalesce(p.proconfig,array[]::text[])))
        then 'unfixed_search_path'
      -- The public invoker RPC requires schema usage and execute on its helper.
      when f.acl_mode = 'private_app' and (r.auth_oid is null or
        not pg_catalog.has_schema_privilege(r.auth_oid,p.pronamespace,'USAGE'))
        then 'missing_private_schema_usage'
      when f.acl_mode in ('app','app_baseline','private_app','trigger') and
        (r.auth_oid is null or r.anon_oid is null
         or pg_catalog.has_function_privilege(r.auth_oid,p.oid,'EXECUTE') is distinct from (f.acl_mode <> 'trigger')
         or pg_catalog.has_function_privilege(r.anon_oid,p.oid,'EXECUTE') is distinct from false)
        then 'unexpected_execute_grants'
      else 'present'
    end as status
  from expected_functions f cross join role_ids r
    left join pg_catalog.pg_proc p on p.oid = pg_catalog.to_regprocedure(f.signature)
),
expected_relations(check_id, schema_name, relation_name) as (
  values ('table.profiles','public','profiles'),('table.debts','public','debts'),
    ('table.customer_advanced_rules','public','customer_advanced_rules'),
    ('table.credit_approval_requests','public','credit_approval_requests'),
    ('table.credit_approval_decisions','public','credit_approval_decisions')
),
relation_results as (
  select e.check_id,
    case when c.oid is null then 'missing'
         when c.relkind not in ('r','p') then 'not_a_table'
         when not c.relrowsecurity then 'rls_disabled'
         else 'present' end as status
  from expected_relations e
  left join pg_catalog.pg_namespace n on n.nspname=e.schema_name
  left join pg_catalog.pg_class c on c.relnamespace=n.oid and c.relname=e.relation_name
),
trigger_result as (
  select 'trigger.debts_advanced_credit_policy_guard'::text as check_id,
    coalesce((
      select case
        when t.tgenabled not in ('O','A') then 'disabled_or_replica_only'
        when t.tgtype <> 7 or t.tgisinternal or t.tgqual is not null or t.tgnargs <> 0
          then 'wrong_trigger_timing_or_scope'
        when t.tgfoid is distinct from
          pg_catalog.to_regprocedure('private.enforce_advanced_customer_credit_policy()')::oid
          then 'wrong_trigger_function'
        else 'present' end
      from pg_catalog.pg_trigger t
      where t.tgrelid=pg_catalog.to_regclass('public.debts')
        and t.tgname='debts_advanced_credit_policy_guard'
    ),'missing') as status
),
checks as (
  select * from function_results
  union all select * from relation_results
  union all select * from trigger_result
)
select case when bool_and(status='present') then 'metadata_ready' else 'blocked' end as outcome,
  count(*)::int as checks,
  count(*) filter(where status<>'present')::int as blockers,
  jsonb_object_agg(check_id,status order by check_id) as details
from checks;
