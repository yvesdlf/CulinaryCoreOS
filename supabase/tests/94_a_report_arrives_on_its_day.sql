-- ---------------------------------------------------------------------------
-- A report arrives on its day (0155)
-- ---------------------------------------------------------------------------

begin;

select id as demo from organizations where name = 'Demo Kitchen' \gset
update organizations set timezone = 'Asia/Makassar' where id = :'demo';

select '── when it next runs, in the venue''s hours' as "──";
select t.expect_value($$ select public.report_next_run('DAILY', null, null, 7::smallint,
    'Asia/Makassar', '2026-12-06 22:00+00')::text $$,
  'daily at 07:00 in a UTC+8 venue, asked at 06:00 there, is in an hour', '2026-12-06 23:00:00+00');
select t.expect_value($$ select public.report_next_run('DAILY', null, null, 7::smallint,
    'Asia/Makassar', '2026-12-06 23:00+00')::text $$,
  'and asked at exactly 07:00, is tomorrow', '2026-12-07 23:00:00+00');
select t.expect_value($$ select public.report_next_run('WEEKLY', 1::smallint, null, 7::smallint,
    'UTC', '2026-12-06 12:00+00')::text $$,
  'weekly on Monday, asked on a Sunday, is the next day', '2026-12-07 07:00:00+00');
select t.expect_value($$ select public.report_next_run('MONTHLY', null, 1::smallint, 7::smallint,
    'UTC', '2026-12-06 12:00+00')::text $$,
  'monthly on the 1st, asked on the 6th, is next month', '2027-01-01 07:00:00+00');
select t.expect_value($$ select string_agg(period_from || '..' || period_to, ' ')
    from (select * from public.report_period('DAILY', '2026-12-07')
          union all select * from public.report_period('WEEKLY', '2026-12-07')
          union all select * from public.report_period('MONTHLY', '2026-12-07')) p $$,
  'a run covers the day, week or month just ended',
  '2026-12-06..2026-12-06 2026-11-30..2026-12-06 2026-11-01..2026-11-30');

select '── who may schedule what' as "──";
set local role authenticated;

select t.act_as('a0000000-0000-0000-0000-000000000004', 'staff@test.local');
select t.expect_refused($$ insert into report_schedules (org_id, report_key, cadence, at_hour)
    values ((select id from organizations where name = 'Demo Kitchen'), 'profit', 'DAILY', 7) $$,
  'somebody who cannot read Pay cannot schedule a report built on it', 'row-level security');

select t.act_as('a0000000-0000-0000-0000-000000000002', 'chef@test.local');
select t.fixture($$ insert into report_schedules (id, org_id, report_key, cadence, day_of_month, at_hour)
    values ('b0000000-0000-4000-8000-000000940001',
            (select id from organizations where name = 'Demo Kitchen'), 'profit', 'MONTHLY', 1, 7) $$);
select t.expect_value($$ select (next_run_at > now())::text || ' ' || created_by_email
    from report_schedules where id = 'b0000000-0000-4000-8000-000000940001' $$,
  'a schedule knows when it next runs, and whose it is', 'true chef@test.local');
select t.expect_refused($$ insert into report_schedules (org_id, report_key, cadence, at_hour)
    values ((select id from organizations where name = 'Demo Kitchen'), 'profit', 'WEEKLY', 7) $$,
  'a weekly schedule needs its day', 'report_schedules_weekly_has_a_day');
select t.expect_value($$ select count(*)::text from public.render_report_csv('profit',
    (select id from organizations where name = 'Demo Kitchen'), '2026-01-01', '2026-01-02') $$,
  'the renderer can be called from the app too', '1');

-- What the chef would see, to compare the scheduled run against.
select count(*) as chef_rows from (select distinct unit_name from unit_profit_daily
  where org_id = :'demo'
    and on_date >= (date_trunc('month', now() at time zone 'Asia/Makassar') - interval '1 month')::date
    and on_date < date_trunc('month', now() at time zone 'Asia/Makassar')::date) u \gset
-- With the demo seed loaded (as in CI) last month has takings, so this is
-- not zero, and a render as the timer, which no gate recognises, would be.
\echo chef sees :chef_rows outlets last month

reset role;
select t.act_as_nobody();
-- Another venue's schedule, by another person.
insert into organizations (id, name, slug) values
  ('b0000000-0000-4000-8000-000000940099', 'T94 Other Venue', 't94-other-venue');
insert into report_schedules (id, org_id, report_key, cadence, at_hour, created_by, created_by_email)
values ('b0000000-0000-4000-8000-000000940002', 'b0000000-0000-4000-8000-000000940099',
        'labour', 'DAILY', 7, 'a0000000-0000-0000-0000-000000000001', 'owner@test.local');

select '── a run' as "──";
-- Make the chef's schedule due now.
update report_schedules set next_run_at = now() - interval '1 minute'
 where id = 'b0000000-0000-4000-8000-000000940001';
select t.expect_value($$ select public.run_due_report_schedules(now())::text $$,
  'the due schedule runs', '1');
select t.expect_value($$ select current_user::text || ' ' || coalesce(nullif(current_setting('request.jwt.claims', true), ''), 'none') $$,
  'and the timer''s own identity is back afterwards', 'postgres none');
select t.expect_value(format($$ select status || ' ' || (row_count = %s)::text || ' '
       || (csv like '"Profit by outlet"%%Venue,"Demo Kitchen"%%for "chef@test.local"%%Outlet,Revenue (net)%%')::text
       || ' ' || (period_to = (date_trunc('month', now() at time zone 'Asia/Makassar') - interval '1 day')::date)::text
    from report_runs where schedule_id = 'b0000000-0000-4000-8000-000000940001' $$, :'chef_rows'),
  'it is rendered as its author would see it, with its caveats, for the month just ended',
  'RENDERED true true true');
select t.expect_value($$ select count(*)::text from notifications
    where kind = 'REPORT_READY' and entity_id = (select id from report_runs
      where schedule_id = 'b0000000-0000-4000-8000-000000940001') $$,
  'and the venue is told, through the outbox', '1');
select t.expect_value($$ select (next_run_at > now() and last_run_at is not null)::text
    from report_schedules where id = 'b0000000-0000-4000-8000-000000940001' $$,
  'the next run moves on', 'true');
select t.expect_value($$ select public.run_due_report_schedules(now())::text $$,
  'running the timer again sends nothing twice', '0');

select '── an author who has left' as "──";
delete from organization_members where user_id = 'a0000000-0000-0000-0000-000000000002'
  and organization_id = :'demo';
update report_schedules set next_run_at = now() - interval '1 minute'
 where id = 'b0000000-0000-4000-8000-000000940001';
select t.expect_value($$ select public.run_due_report_schedules(now())::text $$,
  'the run is not made on their say-so', '1');
select t.expect_value($$ select r.status || ' ' || (r.csv is null)::text || ' ' || s.enabled::text
    from report_runs r join report_schedules s on s.id = r.schedule_id
   where r.schedule_id = 'b0000000-0000-4000-8000-000000940001'
   order by r.created_at desc, r.status desc limit 1 $$,
  'it is skipped, with nothing rendered, and the schedule is switched off', 'SKIPPED true false');

select '── whose eyes' as "──";
set local role authenticated;
select t.act_as('a0000000-0000-0000-0000-000000000001', 'owner@test.local');
select t.expect_value($$ select string_agg(id::text, ',') from report_schedules $$,
  'an owner sees the venue''s schedules, not another venue''s',
  'b0000000-0000-4000-8000-000000940001');
select t.expect_refused($$ insert into report_runs (org_id, schedule_id, report_key, period_from, period_to, status)
    values ((select id from organizations where name = 'Demo Kitchen'),
            'b0000000-0000-4000-8000-000000940001', 'profit', current_date, current_date, 'RENDERED') $$,
  'nobody signed in writes a run', 'permission denied');

reset role;
select t.expect_value($$ select (has_function_privilege('authenticated', 'public.run_due_report_schedules(timestamptz)', 'execute')
       or has_table_privilege('anon', 'public.report_runs', 'select'))::text $$,
  'the timer is not the app''s to fire, and a signed-out caller reads nothing', 'false');
select t.expect_value($$ select count(*)::text from cron.job where jobname = 'run-due-report-schedules' $$,
  'and the timer is set', '1');

rollback;
