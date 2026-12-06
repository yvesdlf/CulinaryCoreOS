-- ---------------------------------------------------------------------------
-- A forgotten clock-out is a short day, not a missing one (0140)
-- ---------------------------------------------------------------------------
-- `labour_cost_daily.open_punches` was always nought: the open punches were
-- filtered out before they were counted. Seeded here so that each of the ways
-- that mattered gives a different, visible answer:
--
--   A day with a finished shift and a forgotten one. The finished shift's
--   hours and cost are unchanged; the day now says it is short.
--
--   A day with only a forgotten clock-out. Before, no row; now a row with
--   unknown (null) hours and, on an hourly rate, unknown cost — flagged.
--
--   A monthly salary on such a day still accrues the day.
--
--   The readers carry it through: the payroll report and the payroll file
--   both count the open punches, and the unit labour view does not turn an
--   unknown cost into a row of nulls.
--
-- Dated two hundred days back on test units, clear of the demo seed's labour
-- and of every other payroll fixture.
-- ---------------------------------------------------------------------------

begin;

select id as demo from organizations where name = 'Demo Kitchen' \gset

insert into business_units (id, org_id, code, name) values
  ('b0000000-0000-4000-8000-000000790001', :'demo', 'ZK9', 'T79 Kitchen');

insert into employees (id, org_id, employee_number, first_name, last_name,
                       started_on, business_unit_id) values
  ('b0000000-0000-4000-8000-000000790010', :'demo', 'T79-H1', 'Hourly', 'Cook',
   current_date - 400, 'b0000000-0000-4000-8000-000000790001'),
  ('b0000000-0000-4000-8000-000000790011', :'demo', 'T79-M1', 'Monthly', 'Chef',
   current_date - 400, 'b0000000-0000-4000-8000-000000790001');

insert into pay_rates (org_id, employee_id, basis, amount, effective_from,
                       set_by_email) values
  (:'demo', 'b0000000-0000-4000-8000-000000790010', 'HOURLY', 40000,
   current_date - 400, 'gm@test.local'),
  (:'demo', 'b0000000-0000-4000-8000-000000790011', 'MONTHLY', 3100000,
   current_date - 400, 'gm@test.local');

-- Hourly, day one: an 8h shift, then a second clock-in nobody clocked out of.
-- Hourly, day two: only a clock-in nobody clocked out of.
-- Monthly, day two: the same.
insert into time_entries (org_id, employee_id, clock_in_at, clock_out_at,
                          break_minutes, recorded_by_email) values
  (:'demo', 'b0000000-0000-4000-8000-000000790010',
   (current_date - 200 + time '09:00') at time zone 'UTC',
   (current_date - 200 + time '17:00') at time zone 'UTC', 0, 'seed@test.local'),
  (:'demo', 'b0000000-0000-4000-8000-000000790010',
   (current_date - 200 + time '18:00') at time zone 'UTC', null, 0, 'seed@test.local'),
  (:'demo', 'b0000000-0000-4000-8000-000000790010',
   (current_date - 199 + time '09:00') at time zone 'UTC', null, 0, 'seed@test.local'),
  (:'demo', 'b0000000-0000-4000-8000-000000790011',
   (current_date - 199 + time '09:00') at time zone 'UTC', null, 0, 'seed@test.local');

set local role authenticated;
select t.act_as('a0000000-0000-0000-0000-000000000001', 'owner@test.local');

select '── open punches: a mixed day is short, and says so ─────────────';

select t.expect_value($$
  select open_punches::text from public.labour_cost_daily
   where employee_id = 'b0000000-0000-4000-8000-000000790010'
     and on_date = current_date - 200$$,
  'the forgotten clock-out on a worked day is counted', '1');

select t.expect_value($$
  select hours::text from public.labour_cost_daily
   where employee_id = 'b0000000-0000-4000-8000-000000790010'
     and on_date = current_date - 200$$,
  'the finished shift''s hours are unchanged by it', '8.000');

select t.expect_value($$
  select cost::text from public.labour_cost_daily
   where employee_id = 'b0000000-0000-4000-8000-000000790010'
     and on_date = current_date - 200$$,
  'and so is its cost: 8h * 40000', '320000.00');

select '── open punches: a day with only a forgotten one still exists ──';

select t.expect_value($$
  select count(*)::text from public.labour_cost_daily
   where employee_id = 'b0000000-0000-4000-8000-000000790010'
     and on_date = current_date - 199$$,
  'the day is there, not dropped', '1');

select t.expect_value($$
  select open_punches::text || ' / ' || coalesce(hours::text, 'unknown')
         || ' / ' || coalesce(cost::text, 'unknown')
    from public.labour_cost_daily
   where employee_id = 'b0000000-0000-4000-8000-000000790010'
     and on_date = current_date - 199$$,
  'flagged, with hours and an hourly cost unknown rather than zero',
  '1 / unknown / unknown');

select t.expect_value($$
  select (cost = round(3100000 / extract(day from
            (date_trunc('month', (current_date - 199)::timestamptz)
             + interval '1 month -1 day')), 2))::text
    from public.labour_cost_daily
   where employee_id = 'b0000000-0000-4000-8000-000000790011'
     and on_date = current_date - 199$$,
  'a monthly salary still accrues the day', 'true');

select '── open punches: the readers carry it through ──────────────────';

select t.expect_value($$
  select open_punches::text || ' / ' || hours::text || ' / ' || days_worked::text
         || ' / ' || avg_hourly::text
    from public.payroll_report(current_date - 200, current_date - 199)
   where employee_number = 'T79-H1'$$,
  'the payroll report: two open, 8h known, two days, 40000 an hour',
  '2 / 8.000 / 2 / 40000.00');

select t.expect_value($$
  select count(*)::text from public.unit_labour_against_revenue
   where business_unit_id = 'b0000000-0000-4000-8000-000000790001'
     and on_date = current_date - 199
     and labour_cost is null$$,
  'the unit labour view does not grow a row of unknowns', '0');

select t.expect_value(
  'select (public.build_payroll_run(' || quote_literal(:'demo') ||
  '::uuid, current_date - 200, current_date - 199) is not null)::text',
  'a payroll run builds over the short days', 'true');

select t.expect_value($$
  select open_punches::text || ' / ' || hours::text
    from public.payroll_lines_for((select id from payroll_runs order by built_at desc limit 1))
   where employee_id = 'b0000000-0000-4000-8000-000000790010'$$,
  'and its line carries both open punches, so the panel lists it as short',
  '2 / 8.000');

rollback;
