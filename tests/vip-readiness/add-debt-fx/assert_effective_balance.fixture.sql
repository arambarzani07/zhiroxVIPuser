do $$
declare
  customer constant uuid := '00000000-0000-4000-8000-000000000001';
  other constant uuid := '00000000-0000-4000-8000-000000000002';
begin
  insert into public.debts values
    (customer,15000,'IQD',false), (customer,12.5,'USD',false),
    (customer,10,'usd',false), (customer,50000,'IQD',true),
    (customer,-100,'IQD',false), (other,50000,'IQD',false);
  insert into public.customer_general_payments values (customer,1000), (other,50);
  if public.get_customer_effective_balance(customer) <> 14000 then
    raise exception 'Local IQD balance must exclude direct USD, deleted/nonpositive and other-customer debts';
  end if;
  raise notice 'PASS local IQD includes canonical rows, not historical explicit USD';

  insert into public.debts values (customer,12.5,'IQD',false);
  if public.get_customer_effective_balance(customer) <> 14012.5 then
    raise exception 'Expected IQD-tagged nominal USD contamination to flow into policy';
  end if;
  raise notice 'PASS baseline mislabelled nominal USD contaminates local IQD balance';

  insert into private.official_balances values (customer,30000);
  insert into private.unmirrored_payments values (customer,400);
  if public.get_customer_effective_balance(customer) <> 29600 then
    raise exception 'Official total precedence and unmirrored general-payment rule changed';
  end if;
  raise notice 'PASS official branch overrides local ledger and deducts unmirrored payments';

  update private.official_balances set balance_iqd = 100 where customer_id=customer;
  if public.get_customer_effective_balance(customer) <> 0 then
    raise exception 'Expected zero floor';
  end if;
  raise notice 'PASS effective balance floors at zero';
end $$;
