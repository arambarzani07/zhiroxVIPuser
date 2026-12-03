-- Synthetic only: stub auth identity and base tables; no real data or secrets.
create role authenticated nologin;
create role anon nologin;
create schema private;
create schema auth;
grant usage on schema private, auth to authenticated;
create function auth.uid() returns uuid language sql stable as $$
 select nullif(current_setting('fixture.uid',true),'')::uuid
$$;
create table public.profiles(id uuid primary key, admin_id uuid, role text not null, can_set_debt_limit boolean default false);
create table public.debts(id uuid primary key default gen_random_uuid(),customer_id uuid not null references public.profiles(id),
 amount numeric not null check(amount>0),remaining numeric not null,is_deleted boolean not null default false,
 due_date date,custom_date date,created_at timestamptz not null default now());
create function private.current_admin_id() returns uuid language sql stable security definer set search_path to '' as $$
 select coalesce(p.admin_id,p.id) from public.profiles p where p.id=auth.uid()
$$;
create function private."current_role"() returns text language sql stable security definer set search_path to '' as $$
 select p.role from public.profiles p where p.id=auth.uid()
$$;
alter table public.profiles enable row level security;
alter table public.debts enable row level security;
create policy fixture_profile_read on public.profiles for select to authenticated
 using (coalesce(admin_id,id)=private.current_admin_id());
create policy fixture_debt_read on public.debts for select to authenticated
 using (exists(select 1 from public.profiles p where p.id=customer_id));
create policy fixture_debt_insert on public.debts for insert to authenticated
 with check (private."current_role"() in ('admin','employee')
   and exists(select 1 from public.profiles p where p.id=customer_id and p.role='customer'));
grant select on public.profiles, public.debts to authenticated;
grant insert on public.debts to authenticated;
insert into public.profiles values
 ('00000000-0000-4000-8000-000000000001',null,'admin',true),
 ('00000000-0000-4000-8000-000000000002','00000000-0000-4000-8000-000000000001','employee',true),
 ('00000000-0000-4000-8000-000000000003','00000000-0000-4000-8000-000000000001','employee',true),
 ('00000000-0000-4000-8000-000000000004','00000000-0000-4000-8000-000000000001','customer',false),
 ('00000000-0000-4000-8000-000000000005','00000000-0000-4000-8000-000000000001','employee',false),
 ('00000000-0000-4000-8000-000000000006',null,'admin',true),
 ('00000000-0000-4000-8000-000000000007','00000000-0000-4000-8000-000000000006','customer',false);
