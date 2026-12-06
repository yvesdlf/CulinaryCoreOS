-- ---------------------------------------------------------------------------
-- A report arrives on its day
-- ---------------------------------------------------------------------------
-- P7.3 of docs/IMPLEMENTATION_CHECKLIST.md: a schedule, a renderer, and
-- delivery through the outbox.
--
-- Every report so far was produced when somebody opened the Reports screen
-- and pressed Export. Nothing produced one on its own.
--
-- ## Whose eyes a scheduled report sees with
--
-- The report views gate themselves on the reader: profit and labour are PAY
-- (`can_read_section('PAY', …)` inside the view), and the tables under them
-- are scoped by venue and outlet. A timer has no reader. Rendering as the
-- database would either show nothing (the gates see no one) or, worse, show
-- everything (row security does not hold the superuser).
--
-- So a schedule renders as the person who made it, through the same role and
-- the same gates as the screen. A scheduled report shows exactly what its
-- author would see if they opened it then. If they have left the venue the
-- run is skipped and the schedule switched off, and the record says why,
-- rather than sending last month's figures on a departed person's say-so.
--
-- ## What is delivered, and what waits
--
-- Each run is kept (report_runs, the CSV itself) and raises REPORT_READY,
-- which goes through the outbox like every other notification. In the app
-- it arrives now. By email or WhatsApp it arrives once those channels have
-- their keys (P7.2): until then the outbox records it as skipped, which is
-- what it does for every message with nowhere to go.
--
-- The CSV carries its caveats in the file, as the screen's export does
-- (lib/report-export.ts): the venue, the period, when it was produced, for
-- whom, and what the figures could not count.
--
-- Two reports to start with, the two the owner reads on a timetable:
-- profit by outlet and labour against revenue.
-- ---------------------------------------------------------------------------

alter type public.notification_kind add value if not exists 'REPORT_READY';

create table if not exists public.report_schedules (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.organizations(id) on delete cascade,
  report_key text not null check (report_key in ('profit', 'labour')),
  cadence text not null check (cadence in ('DAILY', 'WEEKLY', 'MONTHLY')),
  -- 0 = Sunday, as extract(dow) counts. Weekly only.
  weekday smallint check (weekday between 0 and 6),
  -- 1 to 28, so that every month has the day. Monthly only.
  day_of_month smallint check (day_of_month between 1 and 28),
  -- In the venue's own hours.
  at_hour smallint not null default 7 check (at_hour between 0 and 23),
  enabled boolean not null default true,
  next_run_at timestamptz,
  last_run_at timestamptz,
  created_by uuid not null default auth.uid() references auth.users(id) on delete cascade,
  created_by_email text not null default coalesce(auth.jwt() ->> 'email', ''),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint report_schedules_weekly_has_a_day
    check (cadence <> 'WEEKLY' or weekday is not null),
  constraint report_schedules_monthly_has_a_day
    check (cadence <> 'MONTHLY' or day_of_month is not null)
);

create index if not exists report_schedules_due
  on public.report_schedules (next_run_at) where enabled;

create table if not exists public.report_runs (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.organizations(id) on delete cascade,
  schedule_id uuid not null references public.report_schedules(id) on delete cascade,
  report_key text not null,
  period_from date not null,
  period_to date not null,
  status text not null check (status in ('RENDERED', 'SKIPPED')),
  row_count integer not null default 0,
  csv text,
  reason text,
  created_at timestamptz not null default now()
);

create index if not exists report_runs_by_schedule
  on public.report_runs (schedule_id, created_at desc);

/*
 * When a schedule next runs, after a given moment, in the venue's hours.
 */
create or replace function public.report_next_run(
  p_cadence text, p_weekday smallint, p_day_of_month smallint, p_at_hour smallint,
  p_timezone text, p_after timestamptz)
returns timestamptz
language plpgsql immutable
set search_path = ''
as $$
declare
  local_now timestamp := p_after at time zone p_timezone;
  candidate timestamp;
begin
  if p_cadence = 'DAILY' then
    candidate := date_trunc('day', local_now) + make_interval(hours => p_at_hour);
    if candidate <= local_now then candidate := candidate + interval '1 day'; end if;
  elsif p_cadence = 'WEEKLY' then
    candidate := date_trunc('day', local_now) + make_interval(hours => p_at_hour);
    candidate := candidate
      + make_interval(days => ((p_weekday - extract(dow from candidate)::int + 7) % 7));
    if candidate <= local_now then candidate := candidate + interval '7 days'; end if;
  elsif p_cadence = 'MONTHLY' then
    candidate := date_trunc('month', local_now)
      + make_interval(days => p_day_of_month - 1, hours => p_at_hour);
    if candidate <= local_now then
      candidate := date_trunc('month', local_now) + interval '1 month'
        + make_interval(days => p_day_of_month - 1, hours => p_at_hour);
    end if;
  else
    raise exception 'unknown cadence %', p_cadence;
  end if;
  return candidate at time zone p_timezone;
end $$;

/*
 * The period a run covers: the day, week or month that has just ended, as of
 * the venue's date when it runs.
 */
create or replace function public.report_period(p_cadence text, p_on date)
returns table (period_from date, period_to date)
language sql immutable
set search_path = ''
as $$
  select case p_cadence
           when 'DAILY' then p_on - 1
           when 'WEEKLY' then p_on - 7
           else (date_trunc('month', p_on) - interval '1 month')::date end,
         case p_cadence
           when 'MONTHLY' then (date_trunc('month', p_on) - interval '1 day')::date
           else p_on - 1 end;
$$;

create or replace function public.report_schedule_stamp()
returns trigger
language plpgsql
set search_path = ''
as $$
declare tz text;
begin
  select coalesce(o.timezone, 'UTC') into tz from public.organizations o where o.id = new.org_id;
  if tg_op = 'INSERT'
     or (new.cadence, new.weekday, new.day_of_month, new.at_hour, new.enabled)
        is distinct from (old.cadence, old.weekday, old.day_of_month, old.at_hour, old.enabled) then
    new.next_run_at := case when new.enabled then
      public.report_next_run(new.cadence, new.weekday, new.day_of_month, new.at_hour,
                             coalesce(tz, 'UTC'), now()) end;
  end if;
  if tg_op = 'UPDATE' then
    if new.created_by is distinct from old.created_by then
      raise exception 'a schedule stays its author''s: make a new one instead';
    end if;
    new.updated_at := now();
  end if;
  return new;
end $$;

drop trigger if exists report_schedules_stamp on public.report_schedules;
create trigger report_schedules_stamp
  before insert or update on public.report_schedules
  for each row execute function public.report_schedule_stamp();

drop trigger if exists report_schedules_set_org_id on public.report_schedules;
create trigger report_schedules_set_org_id
  before insert on public.report_schedules
  for each row execute function public.set_org_id();

alter table public.report_schedules enable row level security;
alter table public.report_runs enable row level security;

/*
 * Yours, or any in the venue if you run it. Making one needs the section the
 * report reads: a schedule cannot reach further than its author's screen.
 */
drop policy if exists report_schedules_read on public.report_schedules;
create policy report_schedules_read on public.report_schedules for select to authenticated
  using (org_id in (select public.auth_org_ids())
         and (created_by = auth.uid() or public.auth_is_admin(org_id)));

drop policy if exists report_schedules_insert on public.report_schedules;
create policy report_schedules_insert on public.report_schedules for insert to authenticated
  with check (created_by = auth.uid()
              and org_id in (select public.auth_org_ids())
              and public.can_read_section('PAY', org_id));

drop policy if exists report_schedules_update on public.report_schedules;
create policy report_schedules_update on public.report_schedules for update to authenticated
  using (created_by = auth.uid() or public.auth_is_admin(org_id))
  with check (org_id in (select public.auth_org_ids()));

drop policy if exists report_schedules_delete on public.report_schedules;
create policy report_schedules_delete on public.report_schedules for delete to authenticated
  using (created_by = auth.uid() or public.auth_is_admin(org_id));

drop policy if exists report_runs_read on public.report_runs;
create policy report_runs_read on public.report_runs for select to authenticated
  using (exists (select 1 from public.report_schedules s where s.id = schedule_id));

revoke all on public.report_schedules, public.report_runs from anon;
grant select, insert, update, delete on public.report_schedules to authenticated;
grant select on public.report_runs to authenticated;
revoke insert, update, delete on public.report_runs from authenticated;

create or replace function public.csv_field(p text)
returns text
language sql immutable
set search_path = ''
as $$ select case when p is null then '' else '"' || replace(p, '"', '""') || '"' end $$;

/*
 * The CSV for one report and period, read through the caller's own rights.
 * Invoker: whatever the caller may not see is not in it.
 */
create or replace function public.render_report_csv(
  p_report text, p_org uuid, p_from date, p_to date, out csv text, out row_count integer)
language plpgsql stable
set search_path = ''
as $$
declare
  venue text;
  produced text := to_char(now() at time zone 'UTC', 'YYYY-MM-DD HH24:MI') || ' UTC';
  who text := coalesce(auth.jwt() ->> 'email', 'nobody');
  head text;
  body text;
  caveat text;
begin
  select o.name into venue from public.organizations o where o.id = p_org;

  if p_report = 'profit' then
    head := 'Outlet,Revenue (net),Covers,Labour cost,Cost of goods,Waste,Gross profit,Gross profit %,Goods cost with no outlet';
    caveat := 'Labour and goods are only those this person may see. Goods cost with no outlet is shown, not spread.';
    -- array_to_string with '' for null, not concat_ws: concat_ws drops a null
    -- and every column after it moves one to the left.
    select string_agg(array_to_string(array[
             public.csv_field(r.unit_name), r.net::text, r.covers::text, r.labour::text,
             r.goods::text, r.waste::text, r.gp::text,
             (case when r.net > 0 then round(100 * r.gp / r.net, 1) end)::text,
             r.unattributed::text], ',', ''),
             e'\n' order by r.unit_name),
           count(*)
      into body, row_count
      from (select unit_name,
                   round(sum(revenue_net), 2) as net, sum(covers) as covers,
                   round(sum(labour_cost), 2) as labour, round(sum(goods_cost), 2) as goods,
                   round(sum(waste_cost), 2) as waste, round(sum(gross_profit), 2) as gp,
                   round(sum(unattributed_goods_cost), 2) as unattributed
              from public.unit_profit_daily
             where org_id = p_org and on_date between p_from and p_to
             group by unit_name) r;
  elsif p_report = 'labour' then
    head := 'Outlet,Revenue (net),Covers,Hours,Labour cost,Labour % of net';
    caveat := 'Hours and cost are those this person may see. A day with no takings has no percentage.';
    select string_agg(array_to_string(array[
             public.csv_field(r.business_unit_name), r.net::text, r.covers::text, r.hours::text,
             r.labour::text, (case when r.net > 0 then round(100 * r.labour / r.net, 1) end)::text],
             ',', ''),
             e'\n' order by r.business_unit_name),
           count(*)
      into body, row_count
      from (select business_unit_name,
                   round(sum(net), 2) as net, sum(covers) as covers,
                   round(sum(hours), 2) as hours, round(sum(labour_cost), 2) as labour
              from public.unit_labour_against_revenue
             where org_id = p_org and on_date between p_from and p_to
             group by business_unit_name) r;
  else
    raise exception 'no such report: %', p_report;
  end if;

  csv := concat_ws(e'\n',
    public.csv_field(case p_report when 'profit' then 'Profit by outlet'
                                   else 'Labour against revenue' end),
    'Venue,' || public.csv_field(venue),
    'Period,' || p_from || ' to ' || p_to,
    'Produced,' || produced || ' for ' || public.csv_field(who),
    'Note,' || public.csv_field(caveat),
    '',
    head,
    body);
  row_count := coalesce(row_count, 0);
end $$;

revoke all on function public.render_report_csv(text, uuid, date, date) from public, anon;
grant execute on function public.render_report_csv(text, uuid, date, date) to authenticated;

/*
 * Run every schedule that is due. Called by pg_cron as postgres; also safe to
 * call by hand. Each schedule is rendered as its author: the role and the
 * claims are switched for the render only, and switched back before anything
 * is written.
 */
create or replace function public.run_due_report_schedules(p_now timestamptz default now())
returns integer
language plpgsql
set search_path = ''
as $$
declare
  s record;
  tz text;
  member_role public.org_role;
  per record;
  rendered record;
  run_id uuid;
  ran integer := 0;
begin
  for s in
    select * from public.report_schedules
     where enabled and next_run_at <= p_now
     order by next_run_at
     for update skip locked
  loop
    select coalesce(o.timezone, 'UTC') into tz from public.organizations o where o.id = s.org_id;
    select * into per from public.report_period(s.cadence, (p_now at time zone tz)::date);
    select m.role into member_role from public.organization_members m
     where m.organization_id = s.org_id and m.user_id = s.created_by;

    if member_role is null then
      insert into public.report_runs (org_id, schedule_id, report_key, period_from, period_to, status, reason)
      values (s.org_id, s.id, s.report_key, per.period_from, per.period_to, 'SKIPPED',
              s.created_by_email || ' is no longer a member of this venue; the schedule is switched off');
      update public.report_schedules set enabled = false, last_run_at = p_now where id = s.id;
      ran := ran + 1;
      continue;
    end if;

    perform set_config('request.jwt.claims',
      json_build_object('sub', s.created_by, 'email', s.created_by_email, 'role', 'authenticated')::text, true);
    perform set_config('role', 'authenticated', true);
    select * into rendered from public.render_report_csv(s.report_key, s.org_id, per.period_from, per.period_to);
    execute 'reset role';
    perform set_config('request.jwt.claims', '', true);

    insert into public.report_runs (org_id, schedule_id, report_key, period_from, period_to, status, row_count, csv)
    values (s.org_id, s.id, s.report_key, per.period_from, per.period_to, 'RENDERED', rendered.row_count, rendered.csv)
    returning id into run_id;

    insert into public.notifications (org_id, kind, subject, body, audience_role, entity_type, entity_id)
    values (s.org_id, 'REPORT_READY',
            case s.report_key when 'profit' then 'Profit by outlet' else 'Labour against revenue' end
              || ', ' || per.period_from || ' to ' || per.period_to,
            'Scheduled by ' || s.created_by_email || '. Open Reports → Schedules to download it.',
            member_role, 'report_run', run_id);

    update public.report_schedules
       set last_run_at = p_now,
           next_run_at = public.report_next_run(s.cadence, s.weekday, s.day_of_month, s.at_hour, tz, p_now)
     where id = s.id;
    ran := ran + 1;
  end loop;
  return ran;
end $$;

revoke all on function public.run_due_report_schedules(timestamptz) from public, anon, authenticated;

/*
 * Every fifteen minutes, as the other sweeps (0069). A schedule set for 07:00
 * arrives by 07:15.
 */
select cron.schedule('run-due-report-schedules', '*/15 * * * *',
                     $$select public.run_due_report_schedules()$$);
