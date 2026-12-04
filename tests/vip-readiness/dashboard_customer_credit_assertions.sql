-- Inserted before the candidate's final rollback, only in disposable CI.
do $tests$
declare r jsonb;
begin
 perform set_config('fixture.actor','00000000-0000-0000-0000-000000000001',true);
 r:=public.get_admin_dashboard_snapshot();
 if (r->>'total_remaining')::numeric is distinct from 70::numeric
 or (r->>'total_payments')::numeric is distinct from 330::numeric
 or (r->>'unapplied_general_payments_iqd')::numeric is distinct from 1569800::numeric
 or (r->>'total_remaining_usd')::numeric is distinct from 40::numeric then
   raise exception 'projected credit/amount/currency mismatch';
 end if;
 raise notice 'PASS: per-customer partial, excess and zero-balance credit, USD unchanged';
 perform set_config('fixture.actor','00000000-0000-0000-0000-000000000002',true);
 r:=public.get_admin_dashboard_snapshot();
 if (r->>'total_remaining')::numeric is distinct from 50::numeric or (r->>'unapplied_general_payments_iqd')::numeric is distinct from 0::numeric then raise exception 'tenant mismatch'; end if;
 raise notice 'PASS: separate synthetic tenant unaffected';
 perform set_config('fixture.actor','00000000-0000-0000-0000-000000000003',true);
 r:=public.get_admin_dashboard_snapshot();
 if (r->>'total_remaining')::numeric is distinct from 60::numeric or (r->>'total_payments')::numeric is distinct from 20::numeric then raise exception 'native dashboard regression'; end if;
 raise notice 'PASS: non-projection native branch';
 perform set_config('fixture.actor','00000000-0000-0000-0000-000000000011',true);
 begin
  perform public.get_admin_dashboard_snapshot();
  raise exception 'customer was allowed';
 exception when insufficient_privilege then null;
 end;
 raise notice 'PASS: non-admin denied';
 perform set_config('fixture.actor','00000000-0000-0000-0000-000000000001',true);
 insert into private.fixture_official select * from private.fixture_official where customer_id='00000000-0000-0000-0000-000000000011';
 begin
  perform public.get_admin_dashboard_snapshot();
  raise exception 'duplicate mapping was allowed';
 exception when data_exception then null;
 end;
 delete from private.fixture_official where customer_id='00000000-0000-0000-0000-000000000011';
 begin
  perform public.get_admin_dashboard_snapshot();
  raise exception 'missing mapping was allowed';
 exception when data_exception then null;
 end;
 raise notice 'PASS: duplicate and incomplete projection rejected';
 if has_function_privilege('anon','public.get_admin_dashboard_snapshot()','execute') or not has_function_privilege('authenticated','public.get_admin_dashboard_snapshot()','execute') then raise exception 'function grant drift'; end if;
 raise notice 'PASS: execute grants preserved';
end;
$tests$;

-- Verify actual invoker role with fixture RLS, not only owner-context arithmetic.
-- All rows and policies here are synthetic and rolled back.
alter table public.profiles enable row level security;
alter table public.debts enable row level security;
alter table public.payments enable row level security;
alter table public.customer_general_payments enable row level security;
alter table private.fixture_official enable row level security;
alter table private.fixture_projection enable row level security;
create policy fixture_profiles on public.profiles for select to authenticated
  using (id=auth.uid() or admin_id=auth.uid());
create policy fixture_debts on public.debts for select to authenticated
  using (exists (select 1 from public.profiles p where p.id=customer_id and p.admin_id=auth.uid()));
create policy fixture_payments on public.payments for select to authenticated
  using (exists (select 1 from public.debts d where d.id=debt_id));
create policy fixture_general on public.customer_general_payments for select to authenticated
  using (exists (select 1 from public.profiles p where p.id=customer_id and p.admin_id=auth.uid()));
create policy fixture_official on private.fixture_official for select to authenticated
  using (admin_id=auth.uid());
create policy fixture_projection on private.fixture_projection for select to authenticated
  using (admin_id=auth.uid());
-- Earlier negative-case tests removed the first customer's fixture row.
insert into private.fixture_official values
('00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000011',0);
set local role authenticated;
do $roles$
declare r jsonb;
begin
 if current_user <> 'authenticated' then raise exception 'wrong SQL role'; end if;
 perform set_config('fixture.actor','00000000-0000-0000-0000-000000000001',true);
 r:=public.get_admin_dashboard_snapshot();
 if (r->>'total_remaining')::numeric is distinct from 70::numeric
 or (r->>'unapplied_general_payments_iqd')::numeric is distinct from 1569800::numeric
 or (select count(*) from private.fixture_official) <> 3 then
   raise exception 'authenticated admin A RLS mismatch';
 end if;
 perform set_config('fixture.actor','00000000-0000-0000-0000-000000000002',true);
 r:=public.get_admin_dashboard_snapshot();
 if (r->>'total_remaining')::numeric is distinct from 50::numeric
 or (r->>'unapplied_general_payments_iqd')::numeric is distinct from 0::numeric
 or (select count(*) from public.customer_general_payments) <> 0 then
   raise exception 'authenticated admin B RLS mismatch';
 end if;
 perform set_config('fixture.actor','00000000-0000-0000-0000-000000000011',true);
 begin
  perform public.get_admin_dashboard_snapshot();
  raise exception 'authenticated customer was allowed';
 exception when insufficient_privilege then null;
 end;
 raise notice 'PASS: actual authenticated SQL invoker, fixture RLS tenant isolation, customer denial';
end;
$roles$;
reset role;
