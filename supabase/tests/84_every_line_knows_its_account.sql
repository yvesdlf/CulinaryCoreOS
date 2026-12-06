-- ---------------------------------------------------------------------------
-- Every line knows its account, and nothing is posted twice (0145)
-- ---------------------------------------------------------------------------
-- One approved invoice with a meat line at 11% tax and a line in a category
-- nobody mapped. Unmapped, it is refused with the reason in words; mapped,
-- it exports, balances, refuses a second export, and only a failed item can
-- be exported again. Then who may see and do any of it.
-- ---------------------------------------------------------------------------

begin;

select id as demo from organizations where name = 'Demo Kitchen' \gset

-- Start from no mappings: a browser run against the same database may have
-- left some behind (rolled back with everything else at the end).
delete from account_mappings where org_id = :'demo';

insert into suppliers (id, org_id, name) values
  ('b0000000-0000-4000-8000-000000840001', :'demo', 'T84 Supply Co');
insert into products (id, org_id, category, name, pack_unit) values
  ('b0000000-0000-4000-8000-000000840011', :'demo', 'T84 Meat', 'T84 Brisket', 'kg'),
  ('b0000000-0000-4000-8000-000000840012', :'demo', 'T84 Odd', 'T84 Gadget', 'pc');

insert into supplier_invoices (id, org_id, supplier_id, invoice_number, invoice_date, due_date)
values
  ('b0000000-0000-4000-8000-000000840021', :'demo', 'b0000000-0000-4000-8000-000000840001',
   'T84-INV-1', date '2026-11-01', date '2026-12-01'),
  ('b0000000-0000-4000-8000-000000840022', :'demo', 'b0000000-0000-4000-8000-000000840001',
   'T84-INV-DRAFT', date '2026-11-02', date '2026-12-02');

insert into supplier_invoice_lines
  (org_id, invoice_id, product_id, quantity, unit, unit_price, tax_percent, line_total, line_number)
values
  (:'demo', 'b0000000-0000-4000-8000-000000840021', 'b0000000-0000-4000-8000-000000840011',
   10, 'kg', 100000, 11, 1000000, 1),
  (:'demo', 'b0000000-0000-4000-8000-000000840021', 'b0000000-0000-4000-8000-000000840012',
   1, 'pc', 50000, 0, 50000, 2),
  (:'demo', 'b0000000-0000-4000-8000-000000840022', 'b0000000-0000-4000-8000-000000840011',
   1, 'kg', 100000, 11, 100000, 1);

update supplier_invoices set status = 'APPROVED_FOR_PAYMENT'
 where id = 'b0000000-0000-4000-8000-000000840021';

set local role authenticated;
select t.act_as('a0000000-0000-0000-0000-000000000002', 'chef@test.local');

select '── unmapped: refused, and the reason is in words ──────────────────';

select t.expect_value($$
  select string_agg(coalesce(problem, 'ok'), ' | ' order by line_number)
    from public.invoice_posting_lines('b0000000-0000-4000-8000-000000840021')$$,
  'each line says what it is missing',
  'no account for category "T84 Meat", and no default expense account | no account for category "T84 Odd", and no default expense account');

select t.expect_refused($$
  select public.create_accounting_export(array['b0000000-0000-4000-8000-000000840021']::uuid[]) $$,
  'an invoice with an unmapped line is not exported', 'T84-INV-1 cannot post');

select t.expect_value($$
  select coalesce(problems, 'ready') from public.invoices_to_export()
   where invoice_number = 'T84-INV-1'$$,
  'and the waiting list says why, once per reason',
  'no account for category "T84 Meat", and no default expense account; no account for category "T84 Odd", and no default expense account');

select '── mapped: it posts where it should ──────────────────────────────';

insert into ledger_accounts (code, name) values
  ('5010', 'Food cost — meat'), ('5090', 'Other purchases'),
  ('2210', 'Input tax'), ('2000', 'Trade creditors');
insert into account_mappings (kind, source_key, account_id)
select 'PRODUCT_CATEGORY', 'T84 Meat', id from ledger_accounts where code = '5010';

select t.expect_value($$
  select string_agg(coalesce(problem, 'ok'), ' | ' order by line_number)
    from public.invoice_posting_lines('b0000000-0000-4000-8000-000000840021')$$,
  'the meat line now needs only its tax account; the other line still needs one',
  'no account for tax at 11% | no account for category "T84 Odd", and no default expense account');

insert into account_mappings (kind, source_key, account_id)
select 'DEFAULT_EXPENSE', '', id from ledger_accounts where code = '5090';
insert into account_mappings (kind, source_key, account_id)
select 'TAX', '11', id from ledger_accounts where code = '2210';

select t.expect_value($$
  select string_agg(coalesce(problem, 'ok'), ' | ' order by line_number)
    from public.invoice_posting_lines('b0000000-0000-4000-8000-000000840021')$$,
  'without a creditor account it still cannot post',
  'no payables account | no payables account');

insert into account_mappings (kind, source_key, account_id)
select 'PAYABLE', '', id from ledger_accounts where code = '2000';

select t.expect_value($$
  select string_agg(expense_account || '/' || coalesce(tax_account, '-'), ' ' order by line_number)
    from public.invoice_posting_lines('b0000000-0000-4000-8000-000000840021')
   where problem is null$$,
  'meat to 5010 with tax to 2210; the other line falls back to 5090 untaxed',
  '5010/2210 5090/-');

select '── exported once, balanced, and never twice ──────────────────────';

select public.create_accounting_export(
  array['b0000000-0000-4000-8000-000000840021']::uuid[], 'November') as exp \gset

select t.expect_value($$
  select count(*)::text from public.invoices_to_export() where invoice_number = 'T84-INV-1'$$,
  'once exported it leaves the waiting list', '0');

select t.expect_value($$
  select sum(debit)::text || ' = ' || sum(credit)::text
    from public.accounting_export_journal($$ || quote_literal(:'exp') || $$)$$,
  'the journal balances: 1,000,000 + 50,000 + 110,000 tax against the payable',
  '1160000.00000 = 1160000.00000');

select t.expect_value($$
  select string_agg(account || ':' || debit::text || '/' || credit::text, ' ' order by account)
    from public.accounting_export_journal($$ || quote_literal(:'exp') || $$)$$,
  'one debit per line, one per tax rate, one credit to creditors',
  '2000:0/1160000.00000 2210:110000.00000/0 5010:1000000.00000/0 5090:50000.00000/0');

select t.expect_refused($$
  select public.create_accounting_export(array['b0000000-0000-4000-8000-000000840021']::uuid[]) $$,
  'the same invoice cannot be exported twice', 'already in an export');

select t.expect_refused($$
  select public.create_accounting_export(array['b0000000-0000-4000-8000-000000840022']::uuid[]) $$,
  'a draft is not exported', 'not approved for payment');

select t.expect_refused($$
  select public.record_export_result($$ || quote_literal(:'exp') || $$::uuid, 'FAILED') $$,
  'a failure must say why', 'needs the reason');

select public.record_export_result(:'exp'::uuid, 'FAILED', 'provider rejected: closed period') as marked \gset

select t.expect_value($$
  select (public.create_accounting_export(
            array['b0000000-0000-4000-8000-000000840021']::uuid[]) is not null)::text$$,
  'a failed item can be exported again — a retry repeats only what failed', 'true');

select t.expect_value($$
  select count(*)::text from accounting_export_items
   where invoice_id = 'b0000000-0000-4000-8000-000000840021'$$,
  'the failed attempt is kept beside the retry', '2');

select '── who may see and do it ────────────────────────────────────────';

select t.expect_refused($$
  insert into account_mappings (kind, source_key, account_id)
  values ('PAYABLE', '', gen_random_uuid()) $$,
  'a mapping cannot point at an account the venue does not have', 'violates');

select t.act_as('a0000000-0000-0000-0000-000000000004', 'staff@test.local');
select t.expect_value($$
  select (select count(*) from ledger_accounts) + (select count(*) from account_mappings)
       + (select count(*) from accounting_exports)
       + (select count(*) from public.invoice_posting_lines('b0000000-0000-4000-8000-000000840021'))$$,
  'somebody without Purchasing sees no accounts, mappings, exports or lines', '0');

select t.expect_refused($$
  insert into ledger_accounts (code, name) values ('9999', 'Mine') $$,
  'nor creates an account', 'Purchasing');

select t.expect_value($$
  select (has_table_privilege('anon', 'public.ledger_accounts', 'select')
       or has_table_privilege('anon', 'public.accounting_exports', 'select')
       or has_function_privilege('anon', 'public.create_accounting_export(uuid[],text)', 'execute')
       or has_function_privilege('anon', 'public.accounting_export_journal(uuid)', 'execute')
       or has_function_privilege('anon', 'public.invoices_to_export()', 'execute'))::text$$,
  'a signed-out caller is granted none of it', 'false');

reset role;
select t.expect_guarded('ledger_accounts', 'PURCHASING');
select t.expect_guarded('account_mappings', 'PURCHASING');
select t.expect_guarded('accounting_exports', 'PURCHASING');
select t.expect_guarded('accounting_export_items', 'PURCHASING');

rollback;
