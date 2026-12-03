-- Disposable rehearsal only, not a hosted migration.
-- The current Flutter screen enables both buttons iff status = 'pending'.
create function public.get_credit_approval_inbox(p_limit integer default 100)
returns jsonb language plpgsql stable security invoker set search_path to ''
as $fn$
declare
  v_actor uuid := auth.uid();
  v_tenant uuid := private.current_admin_id();
  v_role text := private."current_role"();
  v_result jsonb;
begin
  if v_actor is null or v_tenant is null or not coalesce(v_role = 'admin'
    or (v_role = 'employee' and private.employee_has_permission('can_set_debt_limit')), false)
  then raise exception 'forbidden' using errcode = '42501';
  end if;

  select coalesce(jsonb_agg(jsonb_build_object(
    'id', q.id, 'customer_id', q.customer_id, 'customer_name', q.customer_name,
    'status', q.display_status, 'debt_amount', q.debt_amount,
    'required_approvals', q.required_approvals, 'approved_count',
    (select count(*) from public.credit_approval_decisions d
     where d.request_id = q.id and d.decision = 'approved')
  ) order by (q.display_status = 'pending') desc, q.created_at desc, q.id desc), '[]'::jsonb)
  into v_result
  from (
    select * from (
      select r.id, r.customer_id, r.debt_amount, r.required_approvals, r.created_at,
        p.name as customer_name,
        case when r.status <> 'pending' then r.status
             when r.created_at <= now() - interval '24 hours' then 'expired'
             when r.required_approvals > 1 and r.requested_by = v_actor then 'awaiting_other_reviewer'
             when exists(select 1 from public.credit_approval_decisions d
                         where d.request_id = r.id and d.actor_id = v_actor) then 'already_reviewed'
             else 'pending' end as display_status
      from public.credit_approval_requests r
      join public.profiles p on p.id = r.customer_id and p.admin_id = v_tenant and p.role = 'customer'
      where r.admin_id = v_tenant
    ) scoped
    order by (scoped.display_status = 'pending') desc, scoped.created_at desc, scoped.id desc
    limit greatest(1, least(coalesce(p_limit, 100), 300))
  ) q;
  return v_result;
end;
$fn$;

revoke execute on function public.get_credit_approval_inbox(integer) from public, anon, authenticated;
grant execute on function public.get_credit_approval_inbox(integer) to authenticated;
