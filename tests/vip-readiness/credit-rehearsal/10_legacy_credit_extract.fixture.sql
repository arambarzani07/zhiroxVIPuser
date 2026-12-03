-- EXTRACT FOR DISPOSABLE FIXTURE ONLY. NEVER DEPLOY.
-- zhiroxVIPuser 420906cbc894b6408dedbb6eed2dadf8ca9adbd4
-- 20260929073000_advanced_customer_collection_suite.sql blob 7cb77075c9bd5f0bbe066e11ae935f773260fb29.
create table if not exists public.customer_advanced_rules (
  customer_id uuid primary key references public.profiles(id) on delete cascade,
  admin_id uuid not null references public.profiles(id) on delete cascade,
  credit_frozen boolean not null default false,
  watch_status text not null default 'normal'
    check (watch_status in ('normal','watchlist','blacklist')),
  grace_days integer not null default 0 check (grace_days between 0 and 365),
  max_debt_days integer check (max_debt_days is null or max_debt_days between 1 and 3650),
  manager_approval_amount numeric check (manager_approval_amount is null or manager_approval_amount >= 0),
  two_step_approval_amount numeric check (two_step_approval_amount is null or two_step_approval_amount >= 0),
  auto_vip_enabled boolean not null default false,
  auto_vip_months integer not null default 6 check (auto_vip_months between 1 and 60),
  updated_by uuid references public.profiles(id) on delete set null,
  updated_at timestamptz not null default now()
);
create table if not exists public.credit_approval_requests (
  id uuid primary key default gen_random_uuid(),
  admin_id uuid not null references public.profiles(id) on delete cascade,
  customer_id uuid not null references public.profiles(id) on delete cascade,
  debt_amount numeric not null check (debt_amount > 0),
  projected_balance numeric not null default 0,
  required_approvals integer not null default 1 check (required_approvals in (1,2)),
  status text not null default 'pending'
    check (status in ('pending','approved','rejected','consumed')),
  reason text not null default '',
  requested_by uuid not null references public.profiles(id) on delete cascade,
  decided_at timestamptz,
  consumed_at timestamptz,
  created_at timestamptz not null default now()
);

create table if not exists public.credit_approval_decisions (
  request_id uuid not null references public.credit_approval_requests(id) on delete cascade,
  actor_id uuid not null references public.profiles(id) on delete cascade,
  decision text not null check (decision in ('approved','rejected')),
  note text not null default '',
  created_at timestamptz not null default now(),
  primary key (request_id, actor_id)
);
alter table public.customer_advanced_rules enable row level security;
alter table public.credit_approval_requests enable row level security;
alter table public.credit_approval_decisions enable row level security;
do $policies$
declare t text;
begin
  foreach t in array array[
    'customer_advanced_rules','credit_approval_requests'
  ] loop
    execute format('drop policy if exists %I on public.%I', t || '_tenant_select', t);
    execute format(
      'create policy %I on public.%I for select to authenticated using (admin_id = (select private.current_admin_id()) and (select private."current_role"()) in (''admin'',''employee''))',
      t || '_tenant_select', t
    );
    execute format('drop policy if exists %I on public.%I', t || '_admin_write', t);
    execute format(
      'create policy %I on public.%I for all to authenticated using (admin_id = (select private.current_admin_id()) and (select private."current_role"()) = ''admin'') with check (admin_id = (select private.current_admin_id()) and (select private."current_role"()) = ''admin'')',
      t || '_admin_write', t
    );
  end loop;
end;
$policies$;

drop policy if exists credit_approval_decisions_tenant_select on public.credit_approval_decisions;
create policy credit_approval_decisions_tenant_select
on public.credit_approval_decisions for select to authenticated
using (
  exists (
    select 1 from public.credit_approval_requests r
    where r.id = request_id
      and r.admin_id = (select private.current_admin_id())
      and (select private."current_role"()) in ('admin','employee')
  )
);

drop policy if exists credit_approval_decisions_approver_insert on public.credit_approval_decisions;
create policy credit_approval_decisions_approver_insert
on public.credit_approval_decisions for insert to authenticated
with check (
  actor_id = (select auth.uid())
  and exists (
    select 1
    from public.credit_approval_requests r
    join public.profiles actor on actor.id = (select auth.uid())
    where r.id = request_id
      and r.admin_id = (select private.current_admin_id())
      and (
        actor.role = 'admin'
        or (actor.role = 'employee' and actor.can_set_debt_limit is true)
      )
  )
);
revoke all on public.customer_advanced_rules, public.credit_approval_requests, public.credit_approval_decisions from public, anon;
grant select, insert, update, delete on public.customer_advanced_rules, public.credit_approval_requests, public.credit_approval_decisions to authenticated;
create or replace function private.require_tenant_customer(p_customer_id uuid)
returns uuid
language plpgsql
stable
security invoker
set search_path to ''
as $function$
declare v_admin uuid := (select private.current_admin_id());
begin
  if v_admin is null or (select private."current_role"()) not in ('admin','employee') then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  if not exists (
    select 1 from public.profiles p
    where p.id = p_customer_id and p.admin_id = v_admin and p.role = 'customer'
  ) then
    raise exception 'customer_not_found' using errcode = 'P0002';
  end if;
  return v_admin;
end;
$function$;
create or replace function public.evaluate_customer_credit_policy(
  p_customer_id uuid,p_debt_amount numeric,p_projected_balance numeric
)
returns jsonb
language sql stable security invoker set search_path to ''
as $function$
with ctx as (select private.require_tenant_customer(p_customer_id) admin_id),
r as (
  select coalesce(ar.credit_frozen,false) credit_frozen,
    coalesce(ar.watch_status,'normal') watch_status,
    ar.manager_approval_amount,ar.two_step_approval_amount,
    ar.max_debt_days,ar.grace_days
  from ctx left join public.customer_advanced_rules ar
    on ar.customer_id=p_customer_id and ar.admin_id=ctx.admin_id
),
approved as (
  select q.id,q.required_approvals
  from public.credit_approval_requests q,ctx
  where q.admin_id=ctx.admin_id and q.customer_id=p_customer_id
    and q.status='approved'
    and abs(q.debt_amount-p_debt_amount)<0.01
    and abs(q.projected_balance-p_projected_balance)<0.01
    and q.created_at>now()-interval '24 hours'
  order by q.created_at desc limit 1
)
select jsonb_build_object(
  'decision',
    case
      when r.watch_status='blacklist' or r.credit_frozen then 'blocked'
      when approved.id is not null then 'allowed'
      when r.two_step_approval_amount is not null and p_debt_amount>=r.two_step_approval_amount then 'approval_required'
      when r.manager_approval_amount is not null and p_debt_amount>=r.manager_approval_amount then 'approval_required'
      else 'allowed'
    end,
  'reason',
    case
      when r.watch_status='blacklist' then 'blacklist'
      when r.credit_frozen then 'credit_frozen'
      when approved.id is not null then 'approved_request'
      when r.two_step_approval_amount is not null and p_debt_amount>=r.two_step_approval_amount then 'two_step_approval'
      when r.manager_approval_amount is not null and p_debt_amount>=r.manager_approval_amount then 'manager_approval'
      when r.watch_status='watchlist' then 'watchlist'
      else 'ok'
    end,
  'required_approvals',
    case
      when r.two_step_approval_amount is not null and p_debt_amount>=r.two_step_approval_amount then 2
      when r.manager_approval_amount is not null and p_debt_amount>=r.manager_approval_amount then 1
      else 0
    end,
  'approved_request_id',approved.id,
  'watch_status',r.watch_status,
  'max_debt_days',r.max_debt_days,
  'grace_days',r.grace_days,
  'projected_balance',p_projected_balance
)
from r left join approved on true;
$function$;

create or replace function public.request_credit_approval(
  p_customer_id uuid,p_debt_amount numeric,p_projected_balance numeric,p_reason text default ''
)
returns uuid
language plpgsql security invoker set search_path to ''
as $function$
declare v_admin uuid := private.require_tenant_customer(p_customer_id);
v_policy jsonb; v_required int; v_id uuid;
begin
  if p_debt_amount<=0 then raise exception 'invalid_amount'; end if;
  v_policy:=public.evaluate_customer_credit_policy(p_customer_id,p_debt_amount,p_projected_balance);
  if v_policy->>'decision'<>'approval_required' then raise exception 'approval_not_required'; end if;
  v_required:=greatest(1,least(2,coalesce((v_policy->>'required_approvals')::int,1)));
  insert into public.credit_approval_requests(
    admin_id,customer_id,debt_amount,projected_balance,required_approvals,
    reason,requested_by
  ) values (
    v_admin,p_customer_id,p_debt_amount,p_projected_balance,v_required,
    left(coalesce(p_reason,''),1000),auth.uid()
  ) returning id into v_id;
  return v_id;
end;
$function$;

create or replace function public.decide_credit_approval(
  p_request_id uuid,p_decision text,p_note text default ''
)
returns jsonb
language plpgsql security invoker set search_path to ''
as $function$
declare v_admin uuid:=private.current_admin_id(); v_req public.credit_approval_requests%rowtype;
v_approved int; v_rejected int;
begin
  if p_decision not in ('approved','rejected') then raise exception 'invalid_decision'; end if;
  select * into v_req from public.credit_approval_requests r
  where r.id=p_request_id and r.admin_id=v_admin and r.status='pending'
  for update;
  if not found then raise exception 'request_not_found'; end if;
  if not exists (
    select 1 from public.profiles p
    where p.id=auth.uid() and (
      p.role='admin' or (p.role='employee' and p.can_set_debt_limit is true)
    )
  ) then raise exception 'forbidden' using errcode='42501'; end if;
  if v_req.requested_by=auth.uid() and v_req.required_approvals>1 then
    raise exception 'requester_cannot_self_approve' using errcode='42501';
  end if;
  insert into public.credit_approval_decisions(request_id,actor_id,decision,note)
  values(p_request_id,auth.uid(),p_decision,left(coalesce(p_note,''),1000))
  on conflict(request_id,actor_id) do update set
    decision=excluded.decision,note=excluded.note,created_at=now();
  select count(*) filter(where decision='approved'),
         count(*) filter(where decision='rejected')
  into v_approved,v_rejected
  from public.credit_approval_decisions d where d.request_id=p_request_id;
  if v_rejected>0 then
    update public.credit_approval_requests set status='rejected',decided_at=now()
    where id=p_request_id;
  elsif v_approved>=v_req.required_approvals then
    update public.credit_approval_requests set status='approved',decided_at=now()
    where id=p_request_id;
  end if;
  return jsonb_build_object('approved_count',v_approved,'rejected_count',v_rejected,
    'required_approvals',v_req.required_approvals,
    'status',(select status from public.credit_approval_requests where id=p_request_id));
end;
$function$;

create or replace function public.consume_credit_approval(p_request_id uuid)
returns boolean
language plpgsql security invoker set search_path to ''
as $function$
declare v_admin uuid:=private.current_admin_id(); v_count int;
begin
  update public.credit_approval_requests
  set status='consumed',consumed_at=now()
  where id=p_request_id and admin_id=v_admin and status='approved';
  get diagnostics v_count=row_count;
  return v_count>0;
end;
$function$;
create or replace function private.enforce_advanced_customer_credit_policy()
returns trigger
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v_admin uuid;
  v_rule public.customer_advanced_rules%rowtype;
  v_required integer := 0;
  v_request_id uuid;
  v_base_date date;
  v_projected_balance numeric := 0;
begin
  -- Background/service-role imports do not carry an authenticated end-user
  -- identity. Existing trusted sync pipelines keep their current behavior.
  if auth.uid() is null then
    return new;
  end if;

  select p.admin_id into v_admin
  from public.profiles p
  where p.id=new.customer_id and p.role='customer';

  if v_admin is null then
    return new;
  end if;

  if private.current_admin_id() is distinct from v_admin then
    raise exception 'cross_tenant_debt_write' using errcode='42501';
  end if;

  select * into v_rule
  from public.customer_advanced_rules r
  where r.customer_id=new.customer_id and r.admin_id=v_admin;

  if not found then
    return new;
  end if;

  if v_rule.watch_status='blacklist' then
    raise exception 'customer_blacklisted' using errcode='42501';
  end if;

  if v_rule.credit_frozen then
    raise exception 'customer_credit_frozen' using errcode='42501';
  end if;

  if v_rule.max_debt_days is not null then
    if new.due_date is null then
      raise exception 'debt_due_date_required' using errcode='22023';
    end if;
    v_base_date := coalesce(new.custom_date::date,new.created_at::date,current_date);
    if new.due_date > v_base_date + v_rule.max_debt_days then
      raise exception 'max_debt_days_exceeded' using errcode='22023';
    end if;
  end if;

  if v_rule.two_step_approval_amount is not null
     and new.amount >= v_rule.two_step_approval_amount then
    v_required := 2;
  elsif v_rule.manager_approval_amount is not null
     and new.amount >= v_rule.manager_approval_amount then
    v_required := 1;
  end if;

  if v_required > 0 then
    select coalesce(sum(d.remaining),0)+new.amount
    into v_projected_balance
    from public.debts d
    where d.customer_id=new.customer_id
      and coalesce(d.is_deleted,false)=false;

    select q.id into v_request_id
    from public.credit_approval_requests q
    where q.admin_id=v_admin
      and q.customer_id=new.customer_id
      and q.status='approved'
      and q.required_approvals>=v_required
      and abs(q.debt_amount-new.amount)<0.01
      and abs(q.projected_balance-v_projected_balance)<0.01
      and q.created_at>now()-interval '24 hours'
    order by q.created_at desc,q.id desc
    limit 1
    for update;

    if v_request_id is null then
      raise exception 'credit_approval_required' using errcode='42501';
    end if;

    update public.credit_approval_requests
    set status='consumed',consumed_at=now()
    where id=v_request_id and status='approved';
  end if;

  return new;
end;
$function$;

revoke all on function private.enforce_advanced_customer_credit_policy()
from public,anon,authenticated;

drop trigger if exists debts_advanced_credit_policy_guard on public.debts;
create trigger debts_advanced_credit_policy_guard
before insert on public.debts
for each row execute function private.enforce_advanced_customer_credit_policy();
revoke execute on function public.evaluate_customer_credit_policy(uuid,numeric,numeric),
 public.request_credit_approval(uuid,numeric,numeric,text),public.decide_credit_approval(uuid,text,text),
 public.consume_credit_approval(uuid) from public, anon;
grant execute on function public.evaluate_customer_credit_policy(uuid,numeric,numeric),
 public.request_credit_approval(uuid,numeric,numeric,text),public.decide_credit_approval(uuid,text,text),
 public.consume_credit_approval(uuid) to authenticated;
