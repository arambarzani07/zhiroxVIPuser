-- Disposable synthetic database only. Never point this at hosted Supabase.
create schema auth;
create schema private;
create role authenticated nologin;
create role anon nologin;
create function auth.uid() returns uuid language sql stable as
$$select nullif(current_setting('fixture.actor',true),'')::uuid$$;
create table public.profiles(id uuid primary key, admin_id uuid, role text, approved boolean default true, name text default 'fixture', created_at timestamptz default now(), updated_at timestamptz default now());
create table public.debts(id uuid primary key, customer_id uuid, created_by uuid, amount numeric, remaining numeric, currency text, is_deleted boolean default false, created_at timestamptz default now());
create table public.payments(id uuid primary key, debt_id uuid, created_by uuid, amount numeric, created_at timestamptz default now());
create table public.customer_general_payments(id uuid primary key, customer_id uuid, created_by uuid, amount numeric, created_at timestamptz default now());
create table private.fixture_official(admin_id uuid, customer_id uuid, balance_iqd numeric);
create table private.fixture_projection(admin_id uuid primary key, payload jsonb);
create function private."current_role"() returns text language sql stable as
$$select role from public.profiles where id=auth.uid()$$;
create function private.get_daftar_projection_summary() returns jsonb language sql stable as
$$select coalesce((select payload from private.fixture_projection where admin_id=auth.uid()),'{}'::jsonb)$$;
create function private.get_daftar_official_customer_totals(p uuid) returns table(customer_id uuid,balance_iqd numeric) language sql stable as
$$select f.customer_id,f.balance_iqd from private.fixture_official f where f.admin_id=auth.uid() and (p is null or f.customer_id=p)$$;
create function private.customer_unmirrored_general_paid_total(p uuid) returns numeric language sql stable as
$$select coalesce(sum(g.amount),0) from public.customer_general_payments g join public.profiles c on c.id=g.customer_id where g.customer_id=p and c.admin_id=auth.uid()$$;
create function private.get_customer_virtual_debt_balances(p uuid) returns table(effective_remaining numeric) language sql stable as
$$select remaining from public.debts where customer_id=p and not is_deleted$$;
create function private.get_daftar_mirror_dashboard_totals(p uuid) returns jsonb language sql stable as $$select '{}'::jsonb$$;
insert into public.profiles(id,admin_id,role) values
('00000000-0000-0000-0000-000000000001',null,'admin'),
('00000000-0000-0000-0000-000000000002',null,'admin'),
('00000000-0000-0000-0000-000000000003',null,'admin'),
('00000000-0000-0000-0000-000000000011','00000000-0000-0000-0000-000000000001','customer'),
('00000000-0000-0000-0000-000000000012','00000000-0000-0000-0000-000000000001','customer'),
('00000000-0000-0000-0000-000000000013','00000000-0000-0000-0000-000000000001','customer'),
('00000000-0000-0000-0000-000000000021','00000000-0000-0000-0000-000000000002','customer'),
('00000000-0000-0000-0000-000000000031','00000000-0000-0000-0000-000000000003','customer');
insert into private.fixture_official values
('00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000011',0),
('00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000012',100),
('00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000013',200),
('00000000-0000-0000-0000-000000000002','00000000-0000-0000-0000-000000000021',50);
insert into private.fixture_projection values
('00000000-0000-0000-0000-000000000001','{"official_total_customers":3,"official_total_loan_iqd":400,"official_total_payment_iqd":100,"official_balance_iqd":300,"official_total_loan_usd":50,"official_total_payment_usd":10,"official_balance_usd":40}'),
('00000000-0000-0000-0000-000000000002','{"official_total_customers":1,"official_total_loan_iqd":50,"official_total_payment_iqd":0,"official_balance_iqd":50}');
insert into public.customer_general_payments(id,customer_id,amount) values
('00000000-0000-0000-0000-000000000101','00000000-0000-0000-0000-000000000011',1569750),
('00000000-0000-0000-0000-000000000102','00000000-0000-0000-0000-000000000012',30),
('00000000-0000-0000-0000-000000000103','00000000-0000-0000-0000-000000000013',250),
('00000000-0000-0000-0000-000000000104','00000000-0000-0000-0000-000000000031',20);
insert into public.debts(id,customer_id,amount,remaining,currency) values
('00000000-0000-0000-0000-000000000201','00000000-0000-0000-0000-000000000031',80,80,'IQD');
-- Fixture helpers model tenant context; these are not the hosted RLS policies.
grant usage on schema auth,private,public to authenticated;
grant select on all tables in schema public,private to authenticated;
