-- ---------------------------------------------------------------------------
-- Which days make money, how a day compares, which days were posted (0141)
-- ---------------------------------------------------------------------------
-- Fixed dates in March 2024, so every weekday is the same weekday whenever
-- the suite runs (2024-03-04 was a Monday). Nothing else in the demo or the
-- other fixtures posts takings in 2023 or 2024.
--
-- Each figure is seeded so a wrong implementation gives a different answer:
--
--   sales_variance compares the day with the same weekday 7 and 364 days
--   before, not 365 (a Saturday against a Saturday); the day in between is
--   not in it; against no figure there is no percentage.
--
--   sales_by_weekday averages over the days that traded, not the calendar
--   days (125,000 against 83,333), and returns seven rows even when a weekday
--   never traded.
--
--   posting_calendar says MISSING, PARTIAL and POSTED against the outlets that
--   post in the range, FUTURE after today, and NO_OUTLETS when nobody posts.
-- ---------------------------------------------------------------------------

begin;

select id as demo from organizations where name = 'Demo Kitchen' \gset

insert into business_units (id, org_id, code, name) values
  ('b0000000-0000-4000-8000-000000800001', :'demo', 'ZW1', 'T80 Terrace'),
  ('b0000000-0000-4000-8000-000000800002', :'demo', 'ZW2', 'T80 Lounge');
insert into revenue_channels (id, org_id, code, name, kind) values
  ('b0000000-0000-4000-8000-000000800050', :'demo', 'ZWT', 'T80 till', 'DINE_IN');

insert into daily_takings
  (org_id, business_unit_id, channel_id, on_date, gross_amount, covers,
   commission_amount, source, recorded_by_email, note)
select :'demo', u::uuid, 'b0000000-0000-4000-8000-000000800050', d::date, g, c,
       null, 'SAMPLE', 'x@test.local', 'T-80'
  from (values
    -- Terrace: Saturday 9th, the Saturday before (2nd), the same Saturday 52
    -- weeks before (2023-03-11), the Friday between (8th), Saturday 16th.
    ('b0000000-0000-4000-8000-000000800001', '2024-03-09', 120000, 12),
    ('b0000000-0000-4000-8000-000000800001', '2024-03-02', 100000, 10),
    ('b0000000-0000-4000-8000-000000800001', '2023-03-11', 150000, 15),
    ('b0000000-0000-4000-8000-000000800001', '2023-03-09', 777777, 77),
    ('b0000000-0000-4000-8000-000000800001', '2024-03-08', 999999, 10),
    ('b0000000-0000-4000-8000-000000800001', '2024-03-16',  80000,  8),
    -- Lounge: only on Saturday 9th.
    ('b0000000-0000-4000-8000-000000800002', '2024-03-09',  50000,  5)
  ) as x(u, d, g, c);

set local role authenticated;
select t.act_as('a0000000-0000-0000-0000-000000000001', 'owner@test.local');

select '── variance: a Saturday against the Saturdays before it ────────';

select t.expect_refused($$ select * from public.sales_variance(null) $$,
  'a variance with no date is refused', 'needs a date');

select t.expect_value($$
  select net::text || ' / ' || net_week_before::text || ' / ' || net_year_before::text
    from public.sales_variance('2024-03-09') where business_unit_code = 'ZW1'$$,
  'the day, 7 days before and 364 days before — not the Friday between, not 365',
  '120000.00000 / 100000.00000 / 150000.00000');

select t.expect_value($$
  select vs_week_percent::text || ' / ' || vs_year_percent::text
    from public.sales_variance('2024-03-09') where business_unit_code = 'ZW1'$$,
  'up a fifth on the week, down a fifth on the year', '20.0 / -20.0');

select t.expect_value($$
  select coalesce(vs_week_percent::text, 'none')
    from public.sales_variance('2024-03-09') where business_unit_code = 'ZW2'$$,
  'an outlet with nothing the week before has no percentage, not an infinite one',
  'none');

select '── weekday: averaged over the days that traded ─────────────────';

select t.expect_value($$
  select count(*)::text from public.sales_by_weekday('2024-03-04', '2024-03-24')$$,
  'always seven rows', '7');

select t.expect_value($$
  select calendar_days || ' / ' || trading_days || ' / ' || net::text || ' / '
         || avg_net_per_trading_day::text || ' / ' || avg_spend::text
    from public.sales_by_weekday('2024-03-04', '2024-03-24') where weekday = 6$$,
  'Saturday: 3 on the calendar, 2 traded, 250000, 125000 a trading day, 10000 a cover',
  '3 / 2 / 250000.00000 / 125000.00 / 10000.00');

select t.expect_value($$
  select trading_days || ' / ' || net::text || ' / '
         || coalesce(avg_net_per_trading_day::text, 'none')
    from public.sales_by_weekday('2024-03-04', '2024-03-24') where weekday = 1$$,
  'a Monday that never traded is a row of noughts, not a missing line',
  '0 / 0 / none');

select t.expect_value($$
  select share_of_net::text
    from public.sales_by_weekday('2024-03-04', '2024-03-24') where weekday = 6$$,
  'Saturday''s share is 250000 of 1249999', '20.0');

select t.expect_refused($$
  select * from public.sales_by_weekday('2020-01-01', '2024-01-01')$$,
  'more than two years is refused', 'at most two years');

select '── posting calendar: posted, partly, missing, future ───────────';

select t.expect_value($$
  select string_agg(status, ',' order by on_date)
    from public.posting_calendar('2024-03-07', '2024-03-10')$$,
  'nothing; Terrace only; both; nothing — measured against the two that post',
  'MISSING,PARTIAL,POSTED,MISSING');

select t.expect_value($$
  select outlets_posted || ' of ' || outlets_expected
    from public.posting_calendar('2024-03-07', '2024-03-10') where on_date = '2024-03-08'$$,
  'the partial day says how partial', '1 of 2');

select t.expect_value($$
  select string_agg(distinct status, ',')
    from public.posting_calendar(current_date + 2, current_date + 3)$$,
  'a date after the venue''s today is FUTURE, not MISSING', 'FUTURE');

select t.expect_value($$
  select string_agg(distinct status, ',')
    from public.posting_calendar('2024-01-01', '2024-01-02')$$,
  'a range nobody posts in says so', 'NO_OUTLETS');

select '── all three: gated, and no signed-out caller ──────────────────';

select t.act_as('a0000000-0000-0000-0000-000000000004', 'staff@test.local');

select t.expect_value($$
  select (select count(*) from public.sales_variance('2024-03-09'))
       + (select coalesce(sum(trading_days), 0)
            from public.sales_by_weekday('2024-03-04', '2024-03-24'))
       + (select coalesce(sum(outlets_posted), 0)
            from public.posting_calendar('2024-03-07', '2024-03-10'))$$,
  'somebody without Revenue reads none of it', '0');

select t.expect_value($$
  select (has_function_privilege('anon', 'public.sales_variance(date)', 'execute')
       or has_function_privilege('anon', 'public.sales_by_weekday(date,date)', 'execute')
       or has_function_privilege('anon', 'public.posting_calendar(date,date)', 'execute'))::text$$,
  'a signed-out caller is granted none of them', 'false');

rollback;
