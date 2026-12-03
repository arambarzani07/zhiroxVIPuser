-- Rehearsal-only candidate. Do not apply to any hosted database.
-- Compatible with exact named public RPC signatures of VIP User PR #71.
create function private.vip_stage_request_credit_approval(
  p_customer_id uuid,p_debt_amount numeric,p_projected_balance numeric,p_reason text
) returns uuid
language plpgsql security definer set search_path to ''
as $f$
declare
  v_actor uuid := auth.uid();
  v_role text := private."current_role"();
  v_admin uuid := private.current_admin_id();
  v_policy jsonb;
  v_projection numeric;
  v_required integer;
  v_request uuid;
begin
  -- Operational helpers resolve only active approved actors/tenants (including subscription gate).
  if v_actor is null or v_admin is null or (v_role is distinct from 'admin' and
     (v_role is distinct from 'employee' or private.employee_has_permission('can_add_debts') is distinct from true)) then
    raise exception 'forbidden' using errcode='42501';
  end if;
  if not exists (select 1 from public.profiles p
     where p.id=p_customer_id and p.admin_id=v_admin and p.role='customer') then
    raise exception 'customer_not_found' using errcode='P0002';
  end if;
  if p_debt_amount is null or p_debt_amount <= 0 or p_debt_amount::text in ('NaN','Infinity','-Infinity')
     or p_projected_balance is null or p_projected_balance::text in ('NaN','Infinity','-Infinity') then
    raise exception 'invalid_amount' using errcode='22023';
  end if;
  begin
    v_projection := public.get_customer_effective_balance(p_customer_id)+p_debt_amount;
  exception when undefined_function then
    raise exception 'credit_balance_unavailable' using errcode='55000';
  end;
  if v_projection is null or v_projection::text in ('NaN','Infinity','-Infinity') then
    raise exception 'credit_balance_unavailable' using errcode='55000';
  end if;
  if abs(v_projection-p_projected_balance) >= 0.01 then
    raise exception 'credit_projection_changed' using errcode='22023';
  end if;
  v_policy := public.evaluate_customer_credit_policy(p_customer_id,p_debt_amount,v_projection);
  if v_policy->>'decision' is distinct from 'approval_required' then
    raise exception 'approval_not_required' using errcode='P0001';
  end if;
  v_required := (v_policy->>'required_approvals')::integer;
  if v_required is null or v_required not in (1,2) then
    raise exception 'invalid_credit_policy' using errcode='55000';
  end if;
  insert into public.credit_approval_requests(admin_id,customer_id,debt_amount,projected_balance,
    required_approvals,reason,requested_by)
  values(v_admin,p_customer_id,p_debt_amount,v_projection,v_required,left(coalesce(p_reason,''),1000),v_actor)
  returning id into v_request;
  return v_request;
end;
$f$;

create function private.vip_stage_decide_credit_approval(
  p_request_id uuid,p_decision text,p_note text
) returns jsonb
language plpgsql security definer set search_path to ''
as $f$
declare
  v_actor uuid := auth.uid();
  v_role text := private."current_role"();
  v_admin uuid := private.current_admin_id();
  v_request public.credit_approval_requests%rowtype;
  v_approved integer;
  v_rejected integer;
  v_status text;
  v_projection numeric;
begin
  if v_actor is null or v_admin is null or (v_role is distinct from 'admin' and
     (v_role is distinct from 'employee' or private.employee_has_permission('can_set_debt_limit') is distinct from true)) then
    raise exception 'forbidden' using errcode='42501';
  end if;
  if p_decision is null or p_decision not in ('approved','rejected') then
    raise exception 'invalid_decision' using errcode='22023';
  end if;
  select r.* into v_request from public.credit_approval_requests r
  where r.id=p_request_id and r.admin_id=v_admin and r.status='pending'
    and exists(select 1 from public.profiles p
        where p.id=r.customer_id and p.admin_id=v_admin and p.role='customer')
  for update of r;
  if not found then raise exception 'request_not_found' using errcode='P0001'; end if;
  -- Reuse the evaluator/guard's existing creation-based window, including
  -- its exclusive upper bound. A decision does not extend eligibility.
  if v_request.created_at <= now()-interval '24 hours' then
    raise exception 'credit_approval_expired' using errcode='P0001';
  end if;
  if v_request.required_approvals>1 and v_request.requested_by=v_actor then
    raise exception 'requester_cannot_self_approve' using errcode='42501';
  end if;
  if p_decision='approved' then
    begin
      v_projection := public.get_customer_effective_balance(v_request.customer_id)+v_request.debt_amount;
    exception when undefined_function then
      raise exception 'credit_balance_unavailable' using errcode='55000';
    end;
    if v_projection is null or v_projection::text in ('NaN','Infinity','-Infinity') then
      raise exception 'credit_balance_unavailable' using errcode='55000';
    end if;
    if abs(v_projection-v_request.projected_balance)>=0.01 then
      raise exception 'credit_projection_changed' using errcode='22023';
    end if;
  end if;
  insert into public.credit_approval_decisions(request_id,actor_id,decision,note)
  values(p_request_id,v_actor,p_decision,left(coalesce(p_note,''),1000))
  on conflict(request_id,actor_id) do nothing;
  if not found then raise exception 'already_decided' using errcode='P0001'; end if;
  select count(*) filter(where d.decision='approved'),count(*) filter(where d.decision='rejected')
    into v_approved,v_rejected
  from public.credit_approval_decisions d where d.request_id=p_request_id;
  v_status := case when v_rejected>0 then 'rejected'
                   when v_approved>=v_request.required_approvals then 'approved'
                   else 'pending' end;
  if v_status <> 'pending' then
    update public.credit_approval_requests set status=v_status,decided_at=now()
    where id=p_request_id and status='pending';
    if not found then raise exception 'approval_state_changed' using errcode='55000'; end if;
  end if;
  return jsonb_build_object('approved_count',v_approved,'rejected_count',v_rejected,
    'required_approvals',v_request.required_approvals,'status',v_status);
end;
$f$;

create or replace function public.request_credit_approval(
  p_customer_id uuid,p_debt_amount numeric,p_projected_balance numeric,p_reason text default ''
) returns uuid language sql security invoker set search_path to ''
as $f$ select private.vip_stage_request_credit_approval(p_customer_id,p_debt_amount,p_projected_balance,p_reason) $f$;
create or replace function public.decide_credit_approval(p_request_id uuid,p_decision text,p_note text default '')
returns jsonb language sql security invoker set search_path to ''
as $f$ select private.vip_stage_decide_credit_approval(p_request_id,p_decision,p_note) $f$;

-- Client compatibility after the authoritative debt insert. Never consumes an
-- approval outside the transaction that creates an actual debt.
create or replace function public.consume_credit_approval(p_request_id uuid)
returns boolean language sql stable security invoker set search_path to ''
as $f$
  select coalesce(
    private."current_role"() in ('admin','employee') and exists(
      select 1 from public.credit_approval_requests r
      where r.id=p_request_id and r.admin_id=private.current_admin_id() and r.status='consumed'
    ), false)
$f$;

revoke execute on function private.vip_stage_request_credit_approval(uuid,numeric,numeric,text),
  private.vip_stage_decide_credit_approval(uuid,text,text),
  public.request_credit_approval(uuid,numeric,numeric,text),
  public.decide_credit_approval(uuid,text,text), public.consume_credit_approval(uuid)
from public, anon, authenticated;
grant execute on function private.vip_stage_request_credit_approval(uuid,numeric,numeric,text),
  private.vip_stage_decide_credit_approval(uuid,text,text),
  public.request_credit_approval(uuid,numeric,numeric,text),
  public.decide_credit_approval(uuid,text,text), public.consume_credit_approval(uuid)
to authenticated;

-- Retain existing tenant SELECT RLS and do not widen policies, table grants, or profile access.
-- The owner-side helpers and existing debt trigger are the sole runtime writers here.
revoke insert, update, delete, truncate on public.credit_approval_requests, public.credit_approval_decisions
from public,anon,authenticated;
