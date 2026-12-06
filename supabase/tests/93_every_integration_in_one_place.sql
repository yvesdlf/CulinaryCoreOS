-- ---------------------------------------------------------------------------
-- Every integration in one place, and never a secret (0154)
-- ---------------------------------------------------------------------------

begin;

select id as demo from organizations where name = 'Demo Kitchen' \gset
insert into organizations (id, name, slug) values
  ('b0000000-0000-4000-8000-000000930099', 'T93 Other Venue', 't93-other-venue');

-- A clean slate for what this test reads, inside the transaction.
delete from message_deliveries where org_id = :'demo';
delete from account_mappings where org_id = :'demo';
delete from accounting_export_items where org_id = :'demo';
delete from pos_import_batches where org_id = :'demo';
update message_channels set enabled = false, has_secret = false where org_id = :'demo';
update message_channels set enabled = true, has_secret = true,
       config = config || '{"api_key": "T93-SECRET-MUST-NOT-SHOW"}'::jsonb
 where org_id = :'demo' and kind = 'WHATSAPP';

alter table notifications disable trigger user;
insert into notifications (id, org_id, kind, subject, audience_role) values
  ('b0000000-0000-4000-8000-000000930001', :'demo', 'ORDER_SENT', 'T93', 'CHEF');
alter table notifications enable trigger user;
insert into message_deliveries (org_id, notification_id, kind, destination, status, attempts, last_error, sent_at) values
  (:'demo', 'b0000000-0000-4000-8000-000000930001', 'WHATSAPP', '+620000000093', 'SENT', 1, null, now() - interval '1 day'),
  (:'demo', 'b0000000-0000-4000-8000-000000930001', 'WHATSAPP', '+620000000093', 'FAILED', 5, 'HTTP 401: token expired', null);

set local role authenticated;

select t.act_as('a0000000-0000-0000-0000-000000000002', 'chef@test.local');
select t.expect_refused(format($$ select * from public.integration_status(%L) $$, :'demo'),
  'a chef does not see the integrations', 'only an owner or admin');

select t.act_as('a0000000-0000-0000-0000-000000000001', 'owner@test.local');
select t.expect_refused($$ select * from public.integration_status('b0000000-0000-4000-8000-000000930099') $$,
  'nor does an owner see another venue''s', 'only an owner or admin');

select t.expect_value(format($$
  select state || ' ' || errors || ' ' || last_error || ' ' || (last_activity is not null)::text || ' ' || detail
    from public.integration_status(%L) where area = 'Messaging' and state <> 'NOT_CONFIGURED' $$, :'demo'),
  'a failing channel says so, with the error, the last send and whether a key is stored',
  'FAILING 1 HTTP 401: token expired true Enabled; provider key stored');
select t.expect_value(format($$
  select count(*)::text from public.integration_status(%L) as s
   where s::text like '%%T93-SECRET%%' $$, :'demo'),
  'the key itself appears nowhere', '0');
select t.expect_value(format($$
  select state from public.integration_status(%L) where integration = 'Accounting export (file)' $$, :'demo'),
  'an export with no mappings is not configured, which is not an error', 'NOT_CONFIGURED');
select t.expect_value(format($$
  select state || ' ' || errors from public.integration_status(%L) where integration = 'Till file import' $$, :'demo'),
  'nor is a venue that has never read a till file', 'NOT_CONFIGURED 0');
select t.expect_value(format($$
  select count(*)::text from public.integration_status(%L) where state = 'AWAITING_PROVIDER' $$, :'demo'),
  'the ones not built yet say what they wait on', '6');

reset role;
select t.expect_value($$
  select has_function_privilege('anon', 'public.integration_status(uuid)', 'execute')::text $$,
  'a signed-out caller is not granted it', 'false');

rollback;
