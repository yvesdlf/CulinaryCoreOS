-- ---------------------------------------------------------------------------
-- Pay is approved by a second person, and every read of it is logged
-- ---------------------------------------------------------------------------
-- docs/PERMISSIONS_COST_PAYROLL_DESIGN.md, §2 and §5.
--
-- Payroll already lives in its own tables (pay_rates 0064, payroll_runs and
-- payroll_lines 0114) behind the PAY section, which no role is given by
-- default. Three things were missing:
--
--   1. Approval. A run went from DRAFT straight to EXPORTED, built and sent
--      by the same person. Now a run is approved before it is exported, by
--      someone holding PAY_APPROVE who did not build it.
--
--      One exception, stated rather than hidden: a venue where nobody else
--      could approve (no other owner, nobody else with PAY_APPROVE) would
--      never pay its staff. There the builder may approve their own run, and
--      the run records that no second approver existed.
--
--   2. A record of who read pay. Reads cannot be logged on a table, so the
--      tables are no longer readable directly: SELECT on payroll_lines and
--      pay_rates is revoked from `authenticated`, and they are read through
--      functions that check the section and write payroll_read_log.
--        payroll_lines_for(run)   the lines of one run       PAY read
--        pay_rates_list(org)      the rates                  PAY read
--        my_payslips()            the caller's own lines     their own
--      payroll_runs (dates, status, who built and approved) stays readable
--      to PAY readers: it holds no amounts.
--
--   3. A person's own payslip. An employee reads their own lines of runs
--      that were approved or exported, and nobody else's.
--
-- pay_rate_on (used by labour_cost_daily, which is PAY-gated) becomes a
-- definer function that answers only where the caller may read PAY. Labour
-- cost reads are not logged one by one: they are daily totals per person,
-- read by those who hold PAY, and logging each row of a report would bury
-- the reads that matter.
--
-- The ALL policies on payroll_runs and payroll_lines tested READ where they
-- meant WRITE. No role has write grants on those tables, so they never
-- allowed anything; they are dropped so that what is not granted is plainly
-- not allowed. Writes go through build, approve and export.
-- ---------------------------------------------------------------------------

-- ── 1. Approval ─────────────────────────────────────────────────────────────

alter table public.payroll_runs
  add column if not exists built_by_id uuid,
  add column if not exists approved_at timestamptz,
  add column if not exists approved_by_id uuid,
  add column if not exists approved_by_email text,
  add column if not exists approved_without_second_person boolean not null default false;

create or replace function public.payroll_run_builder()
returns trigger
language plpgsql security definer
set search_path = ''
as $$
begin
  new.built_by_id := auth.uid();
  return new;
end $$;

drop trigger if exists payroll_run_builder on public.payroll_runs;
create trigger payroll_run_builder before insert on public.payroll_runs
  for each row execute function public.payroll_run_builder();

-- Who else could approve: another owner, or another member with PAY_APPROVE.
create or replace function public.payroll_second_approver_exists(p_org uuid, p_builder uuid)
returns boolean
language sql stable security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.organization_members m
     where m.organization_id = p_org
       and m.user_id is distinct from p_builder
       and (m.role = 'OWNER'
            or exists (select 1 from public.member_access a
                        where a.org_id = p_org and a.user_id = m.user_id
                          and a.section_code = 'PAY_APPROVE' and a.level = 'WRITE'
                          and a.business_unit_id is null)));
$$;

revoke all on function public.payroll_second_approver_exists(uuid, uuid) from public, anon, authenticated;

create or replace function public.approve_payroll_run(p_run uuid)
returns void
language plpgsql security definer
set search_path = ''
as $$
declare
  r record;
  alone boolean := false;
  approver uuid;
  approver_email text;
  claims text;
  claim_sub text;
begin
  select * into r from public.payroll_runs where id = p_run for update;
  if r.id is null or not (r.org_id in (select public.auth_org_ids())) then
    raise exception 'there is no such payroll run';
  end if;

  if not public.can_write_section('PAY_APPROVE', r.org_id) then
    raise exception 'you cannot approve payroll' using errcode = '42501',
      hint = 'An owner gives the Approve payroll access.';
  end if;

  if r.status <> 'DRAFT' then
    raise exception 'only a draft run can be approved';
  end if;
  if r.approved_at is not null then
    raise exception 'this run is already approved';
  end if;

  if r.built_by_id is not distinct from auth.uid()
     or (r.built_by_id is null and lower(r.built_by_email) = lower(auth.jwt() ->> 'email')) then
    if public.payroll_second_approver_exists(r.org_id, auth.uid()) then
      raise exception 'you built this run, so someone else approves it'
        using errcode = '42501';
    end if;
    alone := true;
  end if;

  approver := auth.uid();
  approver_email := auth.jwt() ->> 'email';

  /*
   * The approval stamp is written as the system, not as the approver. The
   * Pay edit guard on payroll_runs (0114) would otherwise demand Pay edit
   * access, and approving is a separate right on purpose: the person who
   * approves need not be one who can build or change a run. The checks
   * above are the approver's; the claims are restored straight after.
   */
  claims := current_setting('request.jwt.claims', true);
  claim_sub := current_setting('request.jwt.claim.sub', true);
  perform set_config('request.jwt.claims', '', true);
  perform set_config('request.jwt.claim.sub', '', true);
  update public.payroll_runs
     set approved_at = now(),
         approved_by_id = approver,
         approved_by_email = approver_email,
         approved_without_second_person = alone
   where id = p_run;
  perform set_config('request.jwt.claims', coalesce(claims, ''), true);
  perform set_config('request.jwt.claim.sub', coalesce(claim_sub, ''), true);
end $$;

revoke all on function public.approve_payroll_run(uuid) from public, anon;
grant execute on function public.approve_payroll_run(uuid) to authenticated;

-- Export needs the approval.
do $$
declare
  def text;
  fixed text;
begin
  select pg_get_functiondef('public.export_payroll_run'::regproc) into def;
  fixed := replace(def,
    E'  select count(*) into lines from public.payroll_lines where run_id = p_run;',
    E'  if r.approved_at is null then\n'
    || E'    raise exception ''this run is not approved yet''\n'
    || E'      using errcode = ''42501'', hint = ''Someone with Approve payroll approves it first.'';\n'
    || E'  end if;\n\n'
    || E'  select count(*) into lines from public.payroll_lines where run_id = p_run;');
  if fixed = def then
    raise exception 'export_payroll_run: expected text not found';
  end if;
  execute fixed;
end $$;

drop policy if exists payroll_runs_write on public.payroll_runs;
drop policy if exists payroll_lines_write on public.payroll_lines;

-- ── 2. Reads through functions, and logged ──────────────────────────────────

create table if not exists public.payroll_read_log (
  id          uuid primary key default gen_random_uuid(),
  org_id      uuid not null references public.organizations(id) on delete cascade,
  reader_id   uuid,
  reader_email text,
  what        text not null check (what in ('PAYROLL_LINES', 'PAY_RATES', 'OWN_PAYSLIPS')),
  run_id      uuid,
  rows_read   integer not null,
  read_at     timestamptz not null default now()
);

create index if not exists payroll_read_log_org_at on public.payroll_read_log (org_id, read_at desc);

alter table public.payroll_read_log enable row level security;
revoke all on public.payroll_read_log from anon, authenticated;
grant select on public.payroll_read_log to authenticated;
drop policy if exists payroll_read_log_read on public.payroll_read_log;
create policy payroll_read_log_read on public.payroll_read_log
  for select to authenticated using (public.auth_is_admin(org_id));

revoke select on public.payroll_lines from authenticated, anon;
revoke select on public.pay_rates from authenticated, anon;
-- The export view read the lines as the caller; it is read through
-- payroll_lines_for now.
revoke select on public.payroll_export_lines from authenticated, anon;

drop function if exists public.payroll_lines_for(uuid);
create or replace function public.payroll_lines_for(p_run uuid)
returns table (org_id uuid, run_id uuid, period_from date, period_to date,
               status public.payroll_status, employee_id uuid, employee_number text, employee_name text,
               business_unit_code text, basis public.pay_basis, days_worked integer,
               hours numeric, rate numeric, gross numeric, open_punches integer,
               corrections_applied integer)
language plpgsql security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  r record;
  n integer;
begin
  select * into r from public.payroll_runs pr where pr.id = p_run;
  if r.id is null or not public.can_read_pay_anywhere(r.org_id) then
    raise exception 'there is no such payroll run' using errcode = '42501';
  end if;

  return query
    select l.org_id, l.run_id, r.period_from, r.period_to, r.status, l.employee_id, l.employee_number,
           l.employee_name, l.business_unit_code, l.basis, l.days_worked, l.hours,
           l.rate, l.gross, l.open_punches, l.corrections_applied
      from public.payroll_lines l
     where l.run_id = p_run
       and public.can_read_section('PAY', l.org_id, l.business_unit_id)
     order by l.employee_name;
  get diagnostics n = row_count;

  insert into public.payroll_read_log (org_id, reader_id, reader_email, what, run_id, rows_read)
  values (r.org_id, auth.uid(), auth.jwt() ->> 'email', 'PAYROLL_LINES', p_run, n);
end $$;

revoke all on function public.payroll_lines_for(uuid) from public, anon;
grant execute on function public.payroll_lines_for(uuid) to authenticated;

create or replace function public.pay_rates_list(p_org uuid)
returns setof public.pay_rates
language plpgsql security definer
set search_path = ''
as $$
declare
  n integer;
begin
  -- Nobody without Pay reads a rate; they get none, as the table's own
  -- policy gave them (0064), and the empty read is not logged.
  if not public.can_read_pay_anywhere(p_org) then
    return;
  end if;

  return query
    select r.* from public.pay_rates r
     where r.org_id = p_org
       and public.can_read_section('PAY', r.org_id, public.pay_unit_of_employee(r.employee_id))
     order by r.effective_from desc;
  get diagnostics n = row_count;

  insert into public.payroll_read_log (org_id, reader_id, reader_email, what, rows_read)
  values (p_org, auth.uid(), auth.jwt() ->> 'email', 'PAY_RATES', n);
end $$;

revoke all on function public.pay_rates_list(uuid) from public, anon;
grant execute on function public.pay_rates_list(uuid) to authenticated;

-- ── 3. A person's own payslip ───────────────────────────────────────────────

create or replace function public.my_payslips()
returns table (run_id uuid, period_from date, period_to date, status public.payroll_status,
               basis public.pay_basis, days_worked integer, hours numeric, rate numeric,
               gross numeric, approved_at timestamptz, exported_at timestamptz)
language plpgsql security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  me uuid := public.auth_employee_id();
  org uuid := public.auth_employee_org();
  n integer;
begin
  if me is null then
    return;
  end if;

  return query
    select r.id, r.period_from, r.period_to, r.status, l.basis, l.days_worked, l.hours,
           l.rate, l.gross, r.approved_at, r.exported_at
      from public.payroll_lines l
      join public.payroll_runs r on r.id = l.run_id
     where l.employee_id = me
       and r.status in ('DRAFT', 'EXPORTED')
       and r.approved_at is not null
     order by r.period_from desc;
  get diagnostics n = row_count;

  if org is not null then
    insert into public.payroll_read_log (org_id, reader_id, reader_email, what, rows_read)
    values (org, auth.uid(), auth.jwt() ->> 'email', 'OWN_PAYSLIPS', n);
  end if;
end $$;

revoke all on function public.my_payslips() from public, anon;
grant execute on function public.my_payslips() to authenticated;

-- ── pay_rate_on: definer, and only where the caller reads PAY ────────────────

create or replace function public.pay_rate_on(p_employee uuid, p_day date)
returns table (basis public.pay_basis, amount numeric)
language sql stable security definer
set search_path = ''
as $$
  select r.basis, r.amount
    from public.pay_rates r
   where r.employee_id = p_employee
     and r.effective_from <= p_day
     and public.can_read_section('PAY', r.org_id, public.pay_unit_of_employee(r.employee_id))
   order by r.effective_from desc
   limit 1;
$$;
