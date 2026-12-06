-- ---------------------------------------------------------------------------
-- A till file is read once, and every row of it is checked first (0146)
-- ---------------------------------------------------------------------------
-- Fixed April 2024 dates, two outlets and a till channel of this file's own.
-- ---------------------------------------------------------------------------

begin;

select id as demo from organizations where name = 'Demo Kitchen' \gset

insert into business_units (id, org_id, code, name) values
  ('b0000000-0000-4000-8000-000000850001', :'demo', 'ZI1', 'T85 Bar'),
  ('b0000000-0000-4000-8000-000000850002', :'demo', 'ZI2', 'T85 Terrace');
insert into revenue_channels (id, org_id, code, name, kind) values
  ('b0000000-0000-4000-8000-000000850050', :'demo', 'ZIT', 'T85 till', 'DINE_IN');

-- A day somebody typed by hand.
insert into daily_takings (org_id, business_unit_id, channel_id, on_date, gross_amount, source, recorded_by_email)
values (:'demo', 'b0000000-0000-4000-8000-000000850002', 'b0000000-0000-4000-8000-000000850050',
        '2024-04-10', 55555, 'MANUAL', 'x@test.local');

set local role authenticated;
select t.act_as('a0000000-0000-0000-0000-000000000002', 'chef@test.local');

select '── every row checked first; one bad row refuses the file ─────────';

select t.expect_value($$
  select status || ' | ' || refusal from public.import_takings('FILE', 't85-bad.csv', '[
    {"date":"2024-04-31","outlet":"ZI1","channel":"ZIT","gross":"100"},
    {"date":"2024-04-02","outlet":"NOPE","channel":"ZIT","gross":"1o0"},
    {"date":"2999-01-01","outlet":"ZI1","channel":"ZIT","gross":"100","covers":"2.5"}]'::jsonb)$$,
  'each problem named, by row',
  'REFUSED | row 1: "2024-04-31" is not a date (YYYY-MM-DD); row 2: no outlet with code "NOPE"; row 2: gross "1o0" is not a number; row 3: 2999-01-01 is after today; row 3: covers "2.5" is not a whole number');

select t.expect_value($$
  select count(*)::text from daily_takings where business_unit_id = 'b0000000-0000-4000-8000-000000850001'$$,
  'and nothing from that file was written', '0');

select t.expect_value($$
  select count(*)::text from pos_import_batches where filename = 't85-bad.csv' and status = 'REFUSED'$$,
  'the refused file is kept on record', '1');

select '── a good file: summed per day, refunds negative ───────────────';

select t.expect_value($$
  select status || ' ' || days_written from public.import_takings('FILE', 'april.csv', '[
    {"date":"2024-04-01","outlet":"ZI1","channel":"ZIT","gross":"100000","covers":"10"},
    {"date":"2024-04-01","outlet":"ZI1","channel":"ZIT","gross":"-20000"},
    {"date":"2024-04-02","outlet":"ZI1","channel":"ZIT","gross":"90000","covers":"9","commission":"0"}]'::jsonb)$$,
  'two days written from three rows', 'APPLIED 2');

select t.expect_value($$
  select gross_amount::text || ' ' || covers || ' ' || source from daily_takings
   where business_unit_id = 'b0000000-0000-4000-8000-000000850001' and on_date = '2024-04-01'$$,
  'the refund nets off the day it was given', '80000.00000 10 FILE');

select t.expect_value($$
  select sum(net_amount)::text from revenue_daily
   where business_unit_code = 'ZI1' and on_date between '2024-04-01' and '2024-04-02'$$,
  'and an imported day is in the revenue every report reads', '170000.00000');

select t.expect_refused($$
  select * from public.import_takings('FILE', 'april-again.csv', '[
    {"date":"2024-04-01","outlet":"ZI1","channel":"ZIT","gross":"100000","covers":"10"},
    {"date":"2024-04-01","outlet":"ZI1","channel":"ZIT","gross":"-20000"},
    {"date":"2024-04-02","outlet":"ZI1","channel":"ZIT","gross":"90000","covers":"9","commission":"0"}]'::jsonb)$$,
  'the same file twice is refused, whatever it is called', 'already imported');

select '── overlap: a corrected file replaces; a typed day is kept ──────';

select public.import_takings('FILE', 'april-corrected.csv',
  '[{"date":"2024-04-02","outlet":"ZI1","channel":"ZIT","gross":"95000","covers":"9"}]'::jsonb) as fixed \gset

select t.expect_value($$
  select gross_amount::text from daily_takings
   where business_unit_id = 'b0000000-0000-4000-8000-000000850001' and on_date = '2024-04-02'$$,
  'a newer file replaces a day an older file wrote', '95000.00000');

select t.expect_value($$
  select status || ' | ' || refusal from public.import_takings('FILE', 'clash.csv',
    '[{"date":"2024-04-10","outlet":"ZI2","channel":"ZIT","gross":"1"}]'::jsonb)$$,
  'a day typed by hand is not overwritten; the file is refused, naming it',
  'REFUSED | typed by hand already, not overwritten: 2024-04-10 ZI2 ZIT');

select t.expect_value($$
  select gross_amount::text || ' ' || source from daily_takings
   where business_unit_id = 'b0000000-0000-4000-8000-000000850002' and on_date = '2024-04-10'$$,
  'and the typed day is as it was', '55555.00000 MANUAL');

select t.expect_value($$
  select refusal from public.import_takings('FILE', 'refunds.csv', '[
    {"date":"2024-04-03","outlet":"ZI1","channel":"ZIT","gross":"10"},
    {"date":"2024-04-03","outlet":"ZI1","channel":"ZIT","gross":"-50"}]'::jsonb)$$,
  'a day whose refunds exceed its sales is refused, not stored negative',
  '2024-04-03 ZI1 ZIT: refunds exceed sales (-40)');

select '── the source is a known word; an items file is read once too ───';

select t.expect_refused($$
  update daily_takings set source = 'SOMETHING'
   where business_unit_id = 'b0000000-0000-4000-8000-000000850001' and on_date = '2024-04-01' $$,
  'source is MANUAL, FILE, POS or SAMPLE', 'daily_takings_source_known');

insert into sales_periods (name, starts_on, ends_on, source, content_hash)
values ('T85 March items', '2024-03-01', '2024-03-31', 'IMPORT', 't85-hash');
select t.expect_refused($$
  insert into sales_periods (name, starts_on, ends_on, source, content_hash)
  values ('T85 March items again', '2024-03-01', '2024-03-31', 'IMPORT', 't85-hash') $$,
  'the same items file twice is refused', 'sales_periods_file_once');

select '── who may import ───────────────────────────────────────────────';

select t.act_as('a0000000-0000-0000-0000-000000000004', 'staff@test.local');
select t.expect_refused($$
  select * from public.import_takings('FILE', 'staff.csv',
    '[{"date":"2024-04-05","outlet":"ZI1","channel":"ZIT","gross":"1"}]'::jsonb) $$,
  'somebody without Revenue cannot import takings', '');

select t.expect_value($$
  select count(*)::text from pos_import_batches$$,
  'nor read the import history', '0');

select t.expect_value($$
  select has_function_privilege('anon', 'public.import_takings(text,text,jsonb)', 'execute')::text$$,
  'a signed-out caller is not granted it', 'false');

rollback;
