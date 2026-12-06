-- ---------------------------------------------------------------------------
-- A message that failed is seen, and can be tried again, once (0152)
-- ---------------------------------------------------------------------------

begin;

select id as demo from organizations where name = 'Demo Kitchen' \gset
insert into organizations (id, name, slug) values
  ('b0000000-0000-4000-8000-000000910099', 'T91 Other Venue', 't91-other-venue');

-- Placed directly: the trigger that queues deliveries is not under test.
alter table notifications disable trigger user;
insert into notifications (id, org_id, kind, subject, audience_role) values
  ('b0000000-0000-4000-8000-000000910001', :'demo', 'ORDER_SENT', 'T91 order', 'CHEF'),
  ('b0000000-0000-4000-8000-000000910002', 'b0000000-0000-4000-8000-000000910099', 'ORDER_SENT', 'T91 theirs', 'CHEF');
alter table notifications enable trigger user;
insert into message_deliveries (id, org_id, notification_id, kind, destination, status, attempts, last_error) values
  ('b0000000-0000-4000-8000-000000910010', :'demo', 'b0000000-0000-4000-8000-000000910001',
   'WHATSAPP', '+620000000091', 'FAILED', 5, 'HTTP 401: token expired'),
  ('b0000000-0000-4000-8000-000000910011', :'demo', 'b0000000-0000-4000-8000-000000910001',
   'EMAIL', 'x@example.invalid', 'SENT', 1, null),
  ('b0000000-0000-4000-8000-000000910012', 'b0000000-0000-4000-8000-000000910099',
   'b0000000-0000-4000-8000-000000910002', 'WHATSAPP', '+620000000092', 'FAILED', 5, 'theirs');

set local role authenticated;

select t.act_as('a0000000-0000-0000-0000-000000000004', 'staff@test.local');
select t.expect_value($$ select count(*)::text from failed_deliveries $$,
  'somebody without Messaging sees no failures', '0');
select t.expect_value($$
  select public.retry_delivery('b0000000-0000-4000-8000-000000910010')::text $$,
  'nor can retry one', 'false');

select t.act_as('a0000000-0000-0000-0000-000000000002', 'chef@test.local');

select t.expect_value($$
  select string_agg(channel || ' ' || subject || ' ' || attempts || ' ' || last_error, '; ')
    from failed_deliveries$$,
  'the failure is shown with what it was about and why, and only this venue''s',
  'WHATSAPP T91 order 5 HTTP 401: token expired');

select t.expect_value($$
  select public.retry_delivery('b0000000-0000-4000-8000-000000910010')::text $$,
  'a retry puts it back in the queue', 'true');
select t.expect_value($$
  select status || ' ' || attempts || ' ' || (last_error like 'retried by chef@test.local after: HTTP 401%')::text
    from message_deliveries where id = 'b0000000-0000-4000-8000-000000910010'$$,
  'with fresh attempts, and the record says who retried and what had failed', 'PENDING 0 true');

select t.expect_value($$
  select public.retry_delivery('b0000000-0000-4000-8000-000000910010')::text $$,
  'retrying again does nothing: it is not failed any more', 'false');
select t.expect_value($$
  select count(*)::text from message_deliveries where notification_id = 'b0000000-0000-4000-8000-000000910001'$$,
  'and no second copy was made', '2');

select t.expect_value($$
  select public.retry_delivery('b0000000-0000-4000-8000-000000910011')::text $$,
  'a sent message cannot be sent again this way', 'false');
select t.expect_value($$
  select public.retry_delivery('b0000000-0000-4000-8000-000000910012')::text $$,
  'nor another venue''s', 'false');

reset role;
select t.expect_value($$
  select status from message_deliveries where id = 'b0000000-0000-4000-8000-000000910012'$$,
  'which is still as it was', 'FAILED');
select t.expect_value($$
  select (has_table_privilege('anon', 'public.failed_deliveries', 'select')
       or has_function_privilege('anon', 'public.retry_delivery(uuid)', 'execute'))::text$$,
  'a signed-out caller is granted neither', 'false');

rollback;
