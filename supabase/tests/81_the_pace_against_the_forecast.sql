-- ---------------------------------------------------------------------------
-- The pace against the forecast (0142)
-- ---------------------------------------------------------------------------
-- `sales_pace` lays fifteen days of posted takings beside the stored
-- forecast. Seeded on fixed May 2024 dates on a test outlet, so that:
--
--   a day with takings and a forecast reads both, with one outlet each side;
--   a day with a forecast and no takings reads no actual — not nought, since
--   a day nobody posted is not a day that took nothing;
--   a forecast resting on fewer than three samples is flagged thin;
--   days after the venue's today are marked, and nobody without Revenue
--   reads any of it.
-- ---------------------------------------------------------------------------

begin;

select id as demo from organizations where name = 'Demo Kitchen' \gset

insert into business_units (id, org_id, code, name) values
  ('b0000000-0000-4000-8000-000000810001', :'demo', 'ZP1', 'T81 outlet');
insert into revenue_channels (id, org_id, code, name, kind) values
  ('b0000000-0000-4000-8000-000000810050', :'demo', 'ZPT', 'T81 till', 'DINE_IN');
insert into daily_takings
  (org_id, business_unit_id, channel_id, on_date, gross_amount, covers,
   commission_amount, source, recorded_by_email, note) values
  (:'demo', 'b0000000-0000-4000-8000-000000810001',
   'b0000000-0000-4000-8000-000000810050', '2024-05-10', 100000, 10,
   null, 'SAMPLE', 'x@test.local', 'T-81');
insert into sales_forecasts
  (org_id, business_unit_id, forecast_for, covers, net_sales, weeks_sampled,
   samples_used, made_by_email) values
  (:'demo', 'b0000000-0000-4000-8000-000000810001', '2024-05-10', 9, 90000, 4, 4, 'x@test.local'),
  (:'demo', 'b0000000-0000-4000-8000-000000810001', '2024-05-11', 9, 95000, 4, 4, 'x@test.local'),
  (:'demo', 'b0000000-0000-4000-8000-000000810001', '2024-05-20', 12, 120000, 4, 2, 'x@test.local');

set local role authenticated;
select t.act_as('a0000000-0000-0000-0000-000000000001', 'owner@test.local');

select '── pace: fifteen days, actual beside forecast ──────────────────';

select t.expect_refused($$ select * from public.sales_pace(null) $$,
  'a pace with no day is refused', 'needs a day');

select t.expect_value($$ select count(*)::text from public.sales_pace('2024-05-15') $$,
  'seven days either side and the day itself', '15');

select t.expect_value($$
  select actual_net::text || ' / ' || forecast_net::text || ' / '
         || outlets_actual || ' / ' || outlets_forecast
    from public.sales_pace('2024-05-15') where on_date = '2024-05-10'$$,
  'a posted day reads its takings beside its forecast',
  '100000.00000 / 90000.00000 / 1 / 1');

select t.expect_value($$
  select coalesce(actual_net::text, 'none') || ' / ' || forecast_net::text
    from public.sales_pace('2024-05-15') where on_date = '2024-05-11'$$,
  'a day nobody posted has no actual, not a nought', 'none / 95000.00000');

select t.expect_value($$
  select thin_evidence::text from public.sales_pace('2024-05-15')
   where on_date = '2024-05-20'$$,
  'a forecast on two samples is flagged thin', 'true');

select t.expect_value($$
  select thin_evidence::text from public.sales_pace('2024-05-15')
   where on_date = '2024-05-10'$$,
  'and one on four is not', 'false');

select t.expect_value($$
  select string_agg(is_future::text, ',' order by on_date)
    from (select * from public.sales_pace(current_date) where on_date in
          (current_date, current_date + 2)) x$$,
  'days after the venue''s today are marked as such', 'false,true');

select '── pace: gated, and no signed-out caller ───────────────────────';

select t.act_as('a0000000-0000-0000-0000-000000000004', 'staff@test.local');
select t.expect_value($$
  select (sum(outlets_actual) + sum(outlets_forecast))::text
    from public.sales_pace('2024-05-15')$$,
  'somebody without Revenue reads neither takings nor forecasts', '0');

select t.expect_value($$
  select has_function_privilege('anon', 'public.sales_pace(date)', 'execute')::text$$,
  'a signed-out caller is not granted it', 'false');

rollback;
