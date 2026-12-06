-- ---------------------------------------------------------------------------
-- What is owed: the bucket edges, the venue's calendar, and whose it is (0144)
-- ---------------------------------------------------------------------------
-- 40_closed_periods covers what counts as owed and how credits net off. This
-- covers what it did not: each bucket's edge day, the venue's day rather than
-- the server's, another venue's invoices, and who may read any of it.
-- ---------------------------------------------------------------------------

begin;

select id as demo from organizations where name = 'Demo Kitchen' \gset
insert into organizations (id, name, slug)
values ('b0000000-0000-4000-8000-000000830099', 'T83 Elsewhere', 't83-elsewhere');
\set elsewhere b0000000-0000-4000-8000-000000830099

-- The venue's today, read as somebody in the venue: venue_timezone() needs a
-- caller, and the view will measure against exactly this day.
set local role authenticated;
select t.act_as('a0000000-0000-0000-0000-000000000002', 'chef@test.local');
select (now() at time zone public.venue_timezone())::date as vday \gset
reset role;

insert into suppliers (id, org_id, name) values
  ('b0000000-0000-4000-8000-000000830001', :'demo', 'T83 Edge Co'),
  ('b0000000-0000-4000-8000-000000830002', :'elsewhere', 'T83 Elsewhere Co');

insert into supplier_invoices
  (org_id, supplier_id, invoice_number, invoice_date, due_date, total_amount, status)
select :'demo', 'b0000000-0000-4000-8000-000000830001', n, :'vday'::date - 120,
       :'vday'::date - d, 1000, 'APPROVED_FOR_PAYMENT'
  from (values ('T83-0', 0), ('T83-1', 1), ('T83-30', 30), ('T83-31', 31),
               ('T83-60', 60), ('T83-61', 61), ('T83-90', 90), ('T83-91', 91))
       as x(n, d);

insert into supplier_invoices
  (org_id, supplier_id, invoice_number, invoice_date, due_date, total_amount, status)
values (:'elsewhere', 'b0000000-0000-4000-8000-000000830002', 'T83-ELSEWHERE',
        :'vday'::date - 50, :'vday'::date - 40, 999999, 'APPROVED_FOR_PAYMENT');

set local role authenticated;
select t.act_as('a0000000-0000-0000-0000-000000000002', 'chef@test.local');

select '── each bucket''s edge, by the venue''s day ──────────────────────';

select t.expect_value($$
  select string_agg(bucket, ',' order by days_overdue)
    from ap_aging where invoice_number like 'T83-%' and invoice_number <> 'T83-ELSEWHERE'$$,
  'due today is not yet due; 30 is the last of the first bucket, 31 the next',
  'not yet due,1 to 30,1 to 30,31 to 60,31 to 60,61 to 90,61 to 90,over 90');

select t.expect_value($$
  select days_overdue::text from ap_aging where invoice_number = 'T83-0'$$,
  'an invoice due on the venue''s today is nought days overdue', '0');

select '── whose it is ──────────────────────────────────────────────────';

select t.expect_value($$
  select count(*)::text from ap_aging where invoice_number = 'T83-ELSEWHERE'$$,
  'another venue''s invoice is not in this venue''s ageing', '0');

select t.expect_value($$
  select count(*)::text from ap_by_supplier where supplier_name = 'T83 Elsewhere Co'$$,
  'nor its supplier in what we owe', '0');

select t.act_as('a0000000-0000-0000-0000-000000000004', 'staff@test.local');
select t.expect_value($$
  select (select count(*) from ap_aging) + (select count(*) from ap_by_supplier)$$,
  'somebody without Purchasing reads none of it', '0');

select t.expect_value($$
  select (has_table_privilege('anon', 'public.ap_aging', 'select')
       or has_table_privilege('anon', 'public.ap_by_supplier', 'select'))::text$$,
  'a signed-out caller is granted neither', 'false');

rollback;
