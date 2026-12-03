-- Synthetic metadata fixture only. Never apply to hosted PostgreSQL.
create role authenticated nologin;
create role anon nologin;
create schema private;
grant usage on schema private to authenticated;
create table public.profiles(id uuid);
create table public.debts(id uuid);
alter table public.profiles enable row level security;
alter table public.debts enable row level security;
create function private.current_admin_id() returns uuid language sql as 'select null::uuid';
create function public.get_customer_effective_balance(p_customer_id uuid) returns numeric language sql as 'select null::numeric';
revoke execute on function private.current_admin_id(), public.get_customer_effective_balance(uuid) from public;
grant execute on function private.current_admin_id(), public.get_customer_effective_balance(uuid) to authenticated;
