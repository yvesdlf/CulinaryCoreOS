-- ---------------------------------------------------------------------------
-- An order goes to the supplier only once it is approved, and only once (0151)
-- ---------------------------------------------------------------------------

begin;

select id as demo from organizations where name = 'Demo Kitchen' \gset
select id as kitchen from business_units where org_id = :'demo' and code = 'KITCHEN' \gset

insert into suppliers (id, org_id, name, whatsapp_number) values
  ('b0000000-0000-4000-8000-000000900001', :'demo', 'T90 Supplier', '+620000000090');

-- Raised by somebody else, so the chef may approve it (segregation of duties).
insert into purchase_orders (id, org_id, business_unit_id, reference, supplier_id, status, total_amount, created_by_email)
values ('b0000000-0000-4000-8000-000000900010', :'demo', :'kitchen', 'T90-PO-1',
        'b0000000-0000-4000-8000-000000900001', 'DRAFT', 1000000, 'buyer@test.local');

insert into requisitions (id, org_id, business_unit_id, reference, status, total_amount)
values ('b0000000-0000-4000-8000-000000900020', :'demo', :'kitchen', 'T90-REQ', 'APPROVED', 500000);
insert into purchase_orders (id, org_id, business_unit_id, reference, supplier_id, status, total_amount, requisition_id, created_by_email)
values ('b0000000-0000-4000-8000-000000900011', :'demo', :'kitchen', 'T90-PO-FROM-REQ',
        'b0000000-0000-4000-8000-000000900001', 'DRAFT', 400000,
        'b0000000-0000-4000-8000-000000900020', 'buyer@test.local'),
       ('b0000000-0000-4000-8000-000000900012', :'demo', :'kitchen', 'T90-PO-OVER-REQ',
        'b0000000-0000-4000-8000-000000900001', 'DRAFT', 900000,
        'b0000000-0000-4000-8000-000000900020', 'buyer@test.local');

-- One channel that would really send, so "nothing transmitted" is about the
-- rule and not about an empty outbox.
update message_channels set enabled = true where org_id = :'demo' and kind = 'WHATSAPP';

set local role authenticated;
select t.act_as('a0000000-0000-0000-0000-000000000002', 'chef@test.local');

select '── no approval, no send ─────────────────────────────────────────';

select t.expect_refused($$
  update purchase_orders set status = 'ORDERED' where id = 'b0000000-0000-4000-8000-000000900010' $$,
  'an unapproved order cannot be sent', 'is not approved');

select t.expect_value($$
  select count(*)::text from public.order_send_evidence('b0000000-0000-4000-8000-000000900010')$$,
  'and nothing was queued for the supplier', '0');

select t.expect_refused($$
  insert into purchase_orders (org_id, reference, supplier_id, status)
  values ((select org_id from suppliers where name = 'T90 Supplier'), 'T90-PO-DIRECT',
          'b0000000-0000-4000-8000-000000900001', 'ORDERED') $$,
  'nor can one be created already sent', 'raised as a draft');

select t.expect_refused($$
  update purchase_orders set status = 'ORDERED' where id = 'b0000000-0000-4000-8000-000000900012' $$,
  'an order above its requisition''s approved total is not covered by it', 'is not approved');

select '── approved, it is sent once ────────────────────────────────────';

select t.expect_ok($$
  update purchase_orders set status = 'ORDERED' where id = 'b0000000-0000-4000-8000-000000900011' $$,
  'an order within an approved requisition goes');

-- As the screen sends it: no org_id (recordApproval never sent one).
select t.expect_ok($$
  insert into approval_events (document_type, document_id, action)
  values ('PURCHASE_ORDER', 'b0000000-0000-4000-8000-000000900010', 'APPROVED') $$,
  'an approval made from the screen is accepted (it was refused before 0151)');

select t.expect_ok($$
  update purchase_orders set status = 'ORDERED' where id = 'b0000000-0000-4000-8000-000000900010' $$,
  'an approved order goes');

select t.expect_value($$
  select string_agg(channel || ' ' || destination || ' ' || status, '; ')
    from public.order_send_evidence('b0000000-0000-4000-8000-000000900010')$$,
  'one delivery queued to the supplier''s number, through the outbox',
  'WHATSAPP +620000000090 PENDING');

update purchase_orders set status = 'ORDERED', updated_at = now() where id = 'b0000000-0000-4000-8000-000000900010';

select t.expect_value($$
  select count(*)::text from public.order_send_evidence('b0000000-0000-4000-8000-000000900010')$$,
  'marking it ordered again sends nothing more', '1');

select '── nowhere to send is said, not attempted ───────────────────────';

reset role;
update message_channels set enabled = false where org_id = :'demo' and kind = 'WHATSAPP';
insert into purchase_orders (id, org_id, business_unit_id, reference, supplier_id, status, total_amount, requisition_id, created_by_email)
values ('b0000000-0000-4000-8000-000000900013', :'demo', :'kitchen', 'T90-PO-NO-CHANNEL',
        'b0000000-0000-4000-8000-000000900001', 'DRAFT', 100000,
        'b0000000-0000-4000-8000-000000900020', 'buyer@test.local');
set local role authenticated;
select t.act_as('a0000000-0000-0000-0000-000000000002', 'chef@test.local');
update purchase_orders set status = 'ORDERED' where id = 'b0000000-0000-4000-8000-000000900013';

select t.expect_value($$
  select count(*)::text from public.order_send_evidence('b0000000-0000-4000-8000-000000900013')$$,
  'with no channel configured nothing is queued, so nothing can be transmitted', '0');

select t.act_as('a0000000-0000-0000-0000-000000000004', 'staff@test.local');
select t.expect_value($$
  select count(*)::text from public.order_send_evidence('b0000000-0000-4000-8000-000000900010')$$,
  'somebody without Purchasing sees nothing of where an order went', '0');

rollback;
