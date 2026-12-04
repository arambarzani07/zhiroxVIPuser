-- Read-only regression: credits cannot offset other customers' receivables.
with customers(customer_id,balance,credit) as (
  values (1,0::numeric,1569750::numeric),(2,47220350,0),
         (3,100,30),(4,100,120)
), totals as (
  select sum(balance) as gross,
         sum(least(greatest(balance,0),greatest(credit,0))) as applied,
         sum(greatest(credit-greatest(balance,0),0)) as unapplied,
         sum(greatest(balance-credit,0)) as remaining
  from customers
)
select gross=47220550 and applied=130 and unapplied=1569770
  and remaining=47220420 as passed from totals;
