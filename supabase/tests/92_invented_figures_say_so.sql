-- ---------------------------------------------------------------------------
-- Invented figures say so, and can be removed without touching real ones (0153)
-- ---------------------------------------------------------------------------

begin;

select id as demo from organizations where name = 'Demo Kitchen' \gset
insert into organizations (id, name, slug) values
  ('b0000000-0000-4000-8000-000000920099', 'T92 Other Venue', 't92-other-venue');

insert into sales_periods (id, org_id, name, starts_on, ends_on, source) values
  ('b0000000-0000-4000-8000-000000920001', :'demo', 'T92 invented', '2026-01-01', '2026-01-07', 'SAMPLE'),
  ('b0000000-0000-4000-8000-000000920002', :'demo', 'T92 entered',  '2026-01-08', '2026-01-14', 'MANUAL'),
  ('b0000000-0000-4000-8000-000000920003', :'demo', 'T92 imported', '2026-01-15', '2026-01-21', 'IMPORT'),
  ('b0000000-0000-4000-8000-000000920004', 'b0000000-0000-4000-8000-000000920099',
   'T92 theirs', '2026-01-01', '2026-01-07', 'SAMPLE');

select count(*) as demo_real_takings from daily_takings
 where org_id = :'demo' and source <> 'SAMPLE' \gset

set local role authenticated;

select t.act_as('a0000000-0000-0000-0000-000000000002', 'chef@test.local');
select t.expect_refused($$ select * from public.remove_sample_data(
    (select id from organizations where name = 'Demo Kitchen')) $$,
  'only an owner removes sample data', 'only an owner');

select t.act_as('a0000000-0000-0000-0000-000000000001', 'owner@test.local');
select t.expect_refused($$ update organizations set is_demo = not is_demo where name = 'Demo Kitchen' $$,
  'nobody signed in relabels a venue as a demo, or as real, not even an owner', 'set when it is seeded');
select t.expect_value($$
  select (sample_rows >= 1)::text from public.sample_data_counts(
    (select id from organizations where name = 'Demo Kitchen')) where kind = 'sales periods' $$,
  'the invented rows are counted', 'true');
select t.expect_refused($$ select * from public.remove_sample_data('b0000000-0000-4000-8000-000000920099') $$,
  'an owner here is no owner of another venue', 'only an owner');

select t.expect_value($$
  select (removed >= 1)::text from public.remove_sample_data(
    (select id from organizations where name = 'Demo Kitchen')) where kind = 'sales periods' $$,
  'removing them reports what went', 'true');
select t.expect_value($$
  select string_agg(name, ', ' order by name) from sales_periods where name like 'T92 %' $$,
  'the invented period is gone; what was entered or imported is untouched (another venue''s rows are not visible here)',
  'T92 entered, T92 imported');
select t.expect_value($$
  select sum(sample_rows)::text from public.sample_data_counts(
    (select id from organizations where name = 'Demo Kitchen')) $$,
  'nothing marked SAMPLE is left', '0');
select t.expect_value($$
  select string_agg(removed::text, ',') from public.remove_sample_data(
    (select id from organizations where name = 'Demo Kitchen')) $$,
  'a second run removes nothing', '0,0');

reset role;
select t.expect_value($$
  select string_agg(name, ', ' order by name) from sales_periods where name like 'T92 %' $$,
  'another venue''s samples were not reached', 'T92 entered, T92 imported, T92 theirs');
select t.expect_value(format($$
  select (count(*) = %s)::text from daily_takings where org_id = %L and source <> 'SAMPLE' $$,
  :'demo_real_takings', :'demo'),
  'and no takings a person entered or a file brought in were touched', 'true');
select t.expect_value($$ select is_demo::text from organizations where id = 'b0000000-0000-4000-8000-000000920099' $$,
  'a venue is not a demo unless the seed says so', 'false');
select t.expect_value($$
  select (has_function_privilege('anon', 'public.remove_sample_data(uuid)', 'execute')
       or has_function_privilege('anon', 'public.sample_data_counts(uuid)', 'execute'))::text $$,
  'a signed-out caller is granted neither', 'false');

rollback;
