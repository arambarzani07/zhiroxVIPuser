-- REVIEW ONLY. Not a migration. Do not run until approved and staged.
-- No debt or payment rows changed. Preserve unapplied credit separately.
begin;
do $guard$
begin
  if md5(pg_get_functiondef('public.get_admin_dashboard_snapshot()'::regprocedure)) <> 'cfbe2190278a7a4321472790ef7c0f65' then
    raise exception 'Dashboard function changed since review; reconcile first';
  end if;
end;
$guard$;
CREATE OR REPLACE FUNCTION public.get_admin_dashboard_snapshot()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO ''
AS $function$
declare
  v_result jsonb;
  v_admin_id uuid := auth.uid();
  v_projection jsonb := private.get_daftar_projection_summary();
  v_use_daftar_projection boolean := v_projection <> '{}'::jsonb;
begin
  if private."current_role"() is distinct from 'admin' then
    raise insufficient_privilege using message = 'admin role required';
  end if;

  -- Do not calculate a projected dashboard from ambiguous or incomplete
  -- customer mapping. Each official balance must map to exactly one customer.
  if v_use_daftar_projection and (
    exists (
      select 1
      from private.get_daftar_official_customer_totals(null) x
      group by x.customer_id
      having count(*) <> 1 or bool_or(x.balance_iqd is null)
    )
    or (
      select count(*)
      from private.get_daftar_official_customer_totals(null) x
      join public.profiles p on p.id=x.customer_id
      where p.admin_id=v_admin_id and p.role='customer'
    ) <> coalesce((v_projection->>'official_total_customers')::integer,-1)
    or (
      select coalesce(sum(greatest(x.balance_iqd,0)),0)
      from private.get_daftar_official_customer_totals(null) x
    ) <> coalesce((v_projection->>'official_balance_iqd')::numeric,-1)
  ) then
    raise exception 'daftar_projection_incomplete' using errcode='22000';
  end if;

  with official_customer_ids as materialized (
    select x.customer_id, x.balance_iqd
    from private.get_daftar_official_customer_totals(null) x
  ),
  visible_customer_ids as materialized (
    select p.id
    from public.profiles p
    where p.admin_id = v_admin_id
      and p.role = 'customer'
      and (
        not v_use_daftar_projection
        or exists (
          select 1
          from official_customer_ids o
          where o.customer_id = p.id
        )
      )
  ),
  general_paid as materialized (
    select coalesce(sum(
      case when v_use_daftar_projection
        then least(greatest(coalesce(official.balance_iqd,0),0), greatest(credit.amount,0))
        else credit.amount
      end
    ),0)::numeric as amount,
    coalesce(sum(
      case when v_use_daftar_projection
        then greatest(credit.amount - greatest(coalesce(official.balance_iqd,0),0),0)
        else 0
      end
    ),0)::numeric as unapplied_iqd
    from visible_customer_ids visible
    left join official_customer_ids official on official.customer_id=visible.id
    cross join lateral (
      select private.customer_unmirrored_general_paid_total(visible.id)::numeric as amount
    ) credit
  ),
  recent_rows as materialized (
    select
      d.created_at,
      d.id::text as sort_id,
      jsonb_build_object(
        'id', d.id,
        'event_type', 'debt',
        'amount', d.amount,
        'currency', coalesce(d.currency, 'IQD'),
        'created_at', d.created_at,
        'customer_id', d.customer_id,
        'customer', jsonb_build_object(
          'id', customer.id,
          'name', customer.name,
          'role', customer.role,
          'created_at', customer.created_at,
          'updated_at', customer.updated_at
        ),
        'created_by', case when creator.id is null then null else jsonb_build_object(
          'id', creator.id,
          'name', creator.name,
          'role', creator.role,
          'created_at', creator.created_at,
          'updated_at', creator.updated_at
        ) end
      ) as payload
    from public.debts d
    join visible_customer_ids visible on visible.id = d.customer_id
    join public.profiles customer on customer.id = d.customer_id
    left join public.profiles creator on creator.id = d.created_by
    where d.is_deleted = false
      and d.created_at >= now() - interval '24 hours'
      and d.created_at <= now()

    union all

    select
      pay.created_at,
      pay.id::text as sort_id,
      jsonb_build_object(
        'id', pay.id,
        'event_type', 'payment',
        'payment_scope', 'debt',
        'amount', pay.amount,
        'currency', coalesce(d.currency, 'IQD'),
        'created_at', pay.created_at,
        'customer_id', d.customer_id,
        'debt_id', pay.debt_id,
        'customer', jsonb_build_object(
          'id', customer.id,
          'name', customer.name,
          'role', customer.role,
          'created_at', customer.created_at,
          'updated_at', customer.updated_at
        ),
        'created_by', case when creator.id is null then null else jsonb_build_object(
          'id', creator.id,
          'name', creator.name,
          'role', creator.role,
          'created_at', creator.created_at,
          'updated_at', creator.updated_at
        ) end
      ) as payload
    from public.payments pay
    join public.debts d on d.id = pay.debt_id
    join visible_customer_ids visible on visible.id = d.customer_id
    join public.profiles customer on customer.id = d.customer_id
    left join public.profiles creator on creator.id = pay.created_by
    where d.is_deleted = false
      and pay.created_at >= now() - interval '24 hours'
      and pay.created_at <= now()

    union all

    select
      g.created_at,
      g.id::text as sort_id,
      jsonb_build_object(
        'id', g.id,
        'event_type', 'payment',
        'payment_scope', 'general',
        'amount', g.amount,
        'currency', 'IQD',
        'created_at', g.created_at,
        'customer_id', g.customer_id,
        'debt_id', null,
        'customer', jsonb_build_object(
          'id', customer.id,
          'name', customer.name,
          'role', customer.role,
          'created_at', customer.created_at,
          'updated_at', customer.updated_at
        ),
        'created_by', case when creator.id is null then null else jsonb_build_object(
          'id', creator.id,
          'name', creator.name,
          'role', creator.role,
          'created_at', creator.created_at,
          'updated_at', creator.updated_at
        ) end
      ) as payload
    from public.customer_general_payments g
    join visible_customer_ids visible on visible.id = g.customer_id
    join public.profiles customer on customer.id = g.customer_id
    left join public.profiles creator on creator.id = g.created_by
    where g.created_at >= now() - interval '24 hours'
      and g.created_at <= now()
  ),
  limited_recent_rows as materialized (
    select r.created_at, r.sort_id, r.payload
    from recent_rows r
    order by r.created_at desc, r.sort_id desc
    limit 250
  )
  select jsonb_build_object(
    'total_customers', case
      when v_use_daftar_projection
        then coalesce((v_projection->>'official_total_customers')::integer, 0)
      else (select count(*) from visible_customer_ids)
    end,
    'pending_requests', (
      select count(*)
      from public.profiles p
      where p.admin_id = v_admin_id
        and p.role = 'customer'
        and p.approved = false
    ),
    'total_debt', case
      when v_use_daftar_projection
        then coalesce((v_projection->>'official_total_loan_iqd')::numeric, 0)
      else coalesce((
        select sum(d.amount)
        from public.debts d
        join visible_customer_ids visible on visible.id = d.customer_id
        where d.is_deleted = false
          and upper(coalesce(d.currency, 'IQD')) <> 'USD'
      ), 0)
    end,
    'total_remaining', greatest(
      case
        when v_use_daftar_projection
          then coalesce((v_projection->>'official_balance_iqd')::numeric, 0)
        else coalesce((
          select sum(d.remaining)
          from public.debts d
          join visible_customer_ids visible on visible.id = d.customer_id
          where d.is_deleted = false
            and upper(coalesce(d.currency, 'IQD')) <> 'USD'
        ), 0)
      end - (select amount from general_paid),
      0
    ),
    'total_payments', (
      case
        when v_use_daftar_projection
          then coalesce((v_projection->>'official_total_payment_iqd')::numeric, 0)
        else coalesce((
          select sum(pay.amount)
          from public.payments pay
          join public.debts d on d.id = pay.debt_id
          join visible_customer_ids visible on visible.id = d.customer_id
          where d.is_deleted = false
            and upper(coalesce(d.currency, 'IQD')) <> 'USD'
        ), 0)
      end + (select amount from general_paid)
    ),
    'unapplied_general_payments_iqd', (select unapplied_iqd from general_paid),
    'total_debt_usd', case
      when v_use_daftar_projection
        then coalesce((v_projection->>'official_total_loan_usd')::numeric, 0)
      else coalesce((
        select sum(d.amount)
        from public.debts d
        join visible_customer_ids visible on visible.id = d.customer_id
        where d.is_deleted = false
          and upper(coalesce(d.currency, 'IQD')) = 'USD'
      ), 0)
    end,
    'total_remaining_usd', case
      when v_use_daftar_projection
        then coalesce((v_projection->>'official_balance_usd')::numeric, 0)
      else coalesce((
        select sum(d.remaining)
        from public.debts d
        join visible_customer_ids visible on visible.id = d.customer_id
        where d.is_deleted = false
          and upper(coalesce(d.currency, 'IQD')) = 'USD'
      ), 0)
    end,
    'total_payments_usd', case
      when v_use_daftar_projection
        then coalesce((v_projection->>'official_total_payment_usd')::numeric, 0)
      else coalesce((
        select sum(pay.amount)
        from public.payments pay
        join public.debts d on d.id = pay.debt_id
        join visible_customer_ids visible on visible.id = d.customer_id
        where d.is_deleted = false
          and upper(coalesce(d.currency, 'IQD')) = 'USD'
      ), 0)
    end,
    'pending_debts', (
      select count(*)
      from visible_customer_ids visible
      cross join lateral private.get_customer_virtual_debt_balances(visible.id) v
      where v.effective_remaining > 0
    ),
    'recent_activity', coalesce((
      select jsonb_agg(r.payload order by r.created_at desc, r.sort_id desc)
      from limited_recent_rows r
    ), '[]'::jsonb)
  ) into v_result;

  -- While this tenant is in mirror mode, the official Daftar aggregate is
  -- complete even when individual historical rows are still being imported.
  -- Keep recent activity and pending counts based on materialized local rows.
  return v_result || private.get_daftar_mirror_dashboard_totals(v_admin_id);
end;
$function$;

-- Default rollback. Commit only after backup, role/tenant tests and approval.
rollback;
