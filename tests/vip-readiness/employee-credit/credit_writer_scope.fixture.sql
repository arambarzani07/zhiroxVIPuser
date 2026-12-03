-- Disposable fixture only. Do not apply to any hosted database.
-- This role owns only the two request/review helpers, not any tables or the
-- existing debt guard. Application and PostgREST roles are not members.
create role vip_fixture_credit_writer nologin noinherit nosuperuser
  nocreatedb nocreaterole noreplication nobypassrls;

grant usage on schema public,private,auth to vip_fixture_credit_writer;
grant execute on function auth.uid(), private.current_admin_id(),
  private."current_role"(), private.employee_has_permission(text),
  private.require_tenant_customer(uuid), public.get_customer_effective_balance(uuid),
  public.evaluate_customer_credit_policy(uuid,numeric,numeric)
to vip_fixture_credit_writer;

grant select(id,admin_id,role) on public.profiles to vip_fixture_credit_writer;
grant select(customer_id,remaining,is_deleted) on public.debts to vip_fixture_credit_writer;
grant select(customer_id,amount) on public.fixture_general_payments to vip_fixture_credit_writer;
grant select(customer_id,admin_id,credit_frozen,watch_status,manager_approval_amount,
  two_step_approval_amount,max_debt_days,grace_days)
on public.customer_advanced_rules to vip_fixture_credit_writer;
grant select on public.credit_approval_requests to vip_fixture_credit_writer;
grant insert(admin_id,customer_id,debt_amount,projected_balance,required_approvals,reason,requested_by),
  update(status,decided_at)
on public.credit_approval_requests to vip_fixture_credit_writer;
grant select(request_id,actor_id,decision),insert(request_id,actor_id,decision,note)
on public.credit_approval_decisions to vip_fixture_credit_writer;

alter table public.fixture_general_payments enable row level security;
create policy fixture_writer_profile on public.profiles
  for select to vip_fixture_credit_writer
  using (admin_id=(select private.current_admin_id()) and role='customer');
create policy fixture_writer_debts on public.debts
  for select to vip_fixture_credit_writer
  using (exists(select 1 from public.profiles p where p.id=customer_id));
create policy fixture_writer_general_payments on public.fixture_general_payments
  for select to vip_fixture_credit_writer
  using (exists(select 1 from public.profiles p where p.id=customer_id));
create policy fixture_writer_credit_rules on public.customer_advanced_rules
  for select to vip_fixture_credit_writer
  using (admin_id=(select private.current_admin_id()));
create policy fixture_writer_requests_read on public.credit_approval_requests
  for select to vip_fixture_credit_writer
  using (admin_id=(select private.current_admin_id()));
create policy fixture_writer_requests_insert on public.credit_approval_requests
  for insert to vip_fixture_credit_writer
  with check (admin_id=(select private.current_admin_id())
    and requested_by=(select auth.uid())
    and exists(select 1 from public.profiles p where p.id=customer_id));
create policy fixture_writer_requests_review on public.credit_approval_requests
  for update to vip_fixture_credit_writer
  using (admin_id=(select private.current_admin_id()) and status='pending')
  with check (admin_id=(select private.current_admin_id()) and status in ('approved','rejected'));
create policy fixture_writer_decisions_read on public.credit_approval_decisions
  for select to vip_fixture_credit_writer
  using (exists(select 1 from public.credit_approval_requests r where r.id=request_id));
create policy fixture_writer_decisions_insert on public.credit_approval_decisions
  for insert to vip_fixture_credit_writer
  with check (actor_id=(select auth.uid()) and exists(
    select 1 from public.credit_approval_requests r where r.id=request_id and r.status='pending'
  ));

alter function private.vip_stage_request_credit_approval(uuid,numeric,numeric,text) owner to vip_fixture_credit_writer;
alter function private.vip_stage_decide_credit_approval(uuid,text,text) owner to vip_fixture_credit_writer;
