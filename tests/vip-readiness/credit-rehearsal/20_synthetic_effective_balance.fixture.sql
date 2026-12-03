-- Disposable-only synthetic balance fixture; NOT the actual API implementation.
create table public.fixture_general_payments(customer_id uuid primary key, amount numeric not null);
insert into public.fixture_general_payments values('00000000-0000-4000-8000-000000000004',35);
create function public.get_customer_effective_balance(p_customer_id uuid) returns numeric
language sql stable set search_path to '' as $$
  select case when current_setting('fixture.balance_missing',true)='yes' then null
         else coalesce((select sum(remaining) from public.debts where customer_id=p_customer_id and not is_deleted),0)
              - coalesce((select amount from public.fixture_general_payments where customer_id=p_customer_id),0)
         end
$$;
