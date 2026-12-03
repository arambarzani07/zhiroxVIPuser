-- Operational helpers below are synthetic equivalents of the verified role contract.
alter table public.profiles add column active boolean not null default true,
  add column approved boolean not null default true,
  add column subscription_end timestamptz,
  add column can_add_debts boolean not null default false;
update public.profiles set can_add_debts=true where role='employee';
create table public.employee_permissions(employee_id uuid primary key references public.profiles(id),
  admin_id uuid not null references public.profiles(id),can_add_debts boolean not null,can_set_debt_limit boolean not null);
alter table public.employee_permissions enable row level security;
create or replace function private.current_admin_id() returns uuid
language sql stable security definer set search_path to '' as $f$
select tenant.id from public.profiles p join public.profiles tenant
 on tenant.id=case when p.role='admin' then p.id else p.admin_id end
 where p.id=auth.uid() and p.active and p.approved and tenant.active and tenant.approved
   and tenant.role='admin' and (tenant.subscription_end is null or tenant.subscription_end>=now())
$f$;
create or replace function private."current_role"() returns text
language sql stable security definer set search_path to '' as $f$
select p.role from public.profiles p where p.id=auth.uid() and private.current_admin_id() is not null
$f$;
create function private.employee_has_permission(permission_name text) returns boolean
language sql stable security definer set search_path to '' as $f$
 select coalesce((select case permission_name when 'can_add_debts' then can_add_debts
       when 'can_set_debt_limit' then can_set_debt_limit else false end
    from public.employee_permissions ep where employee_id=auth.uid() and admin_id=private.current_admin_id()),false)
$f$;
revoke execute on function private.employee_has_permission(text) from public,anon;
grant execute on function private.employee_has_permission(text) to authenticated;
insert into public.profiles(id,admin_id,role,can_set_debt_limit,active,approved) values
 ('00000000-0000-4000-8000-000000000008','00000000-0000-4000-8000-000000000001','employee',true,false,true),
 ('00000000-0000-4000-8000-000000000009','00000000-0000-4000-8000-000000000001','employee',true,true,false),
 ('00000000-0000-4000-8000-000000000010','00000000-0000-4000-8000-000000000001','employee',true,true,true);
insert into public.employee_permissions
 select p.id,p.admin_id,p.id not in ('00000000-0000-4000-8000-000000000005'),
   p.can_set_debt_limit and p.id not in ('00000000-0000-4000-8000-000000000010')
 from public.profiles p where p.role='employee';
