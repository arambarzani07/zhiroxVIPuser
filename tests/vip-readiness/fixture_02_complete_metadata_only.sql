-- Deliberately inert synthetic fixtures only. Passing the catalog check is NOT proof of real behavior.
create table public.customer_advanced_rules(id uuid);
create table public.credit_approval_requests(id uuid);
create table public.credit_approval_decisions(id uuid);
alter table public.customer_advanced_rules enable row level security;
alter table public.credit_approval_requests enable row level security;
alter table public.credit_approval_decisions enable row level security;
create function public.evaluate_customer_credit_policy(p_customer_id uuid,p_debt_amount numeric,p_projected_balance numeric)
returns jsonb language sql stable security invoker set search_path to '' as 'select null::jsonb';
create function public.consume_credit_approval(p_request_id uuid)
returns boolean language sql security invoker set search_path to '' as 'select false';
create function private.require_tenant_customer(p_customer_id uuid)
returns uuid language sql stable security invoker set search_path to '' as 'select null::uuid';
create function private.enforce_advanced_customer_credit_policy() returns trigger
language plpgsql security definer set search_path to '' as 'begin return new; end';
revoke execute on function public.evaluate_customer_credit_policy(uuid,numeric,numeric), public.consume_credit_approval(uuid),
  private.require_tenant_customer(uuid), private.enforce_advanced_customer_credit_policy() from public;
grant execute on function public.evaluate_customer_credit_policy(uuid,numeric,numeric),
  public.consume_credit_approval(uuid),private.require_tenant_customer(uuid) to authenticated;
create trigger debts_advanced_credit_policy_guard before insert on public.debts
  for each row execute function private.enforce_advanced_customer_credit_policy();
