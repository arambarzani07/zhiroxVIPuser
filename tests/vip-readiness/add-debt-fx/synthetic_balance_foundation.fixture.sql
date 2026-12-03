create schema private;
create table private.official_balances(customer_id uuid, balance_iqd numeric);
create table private.unmirrored_payments(customer_id uuid, amount numeric);
create table public.debts(customer_id uuid, remaining numeric, currency text, is_deleted boolean);
create table public.customer_general_payments(customer_id uuid, amount numeric);
create function private.get_daftar_official_customer_totals(uuid)
returns table (balance_iqd numeric) language sql stable as
$$ select balance_iqd from private.official_balances where customer_id=$1 $$;
create function private.customer_unmirrored_general_paid_total(uuid)
returns numeric language sql stable as
$$ select sum(amount) from private.unmirrored_payments where customer_id=$1 $$;
