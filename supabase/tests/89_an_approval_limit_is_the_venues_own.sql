-- ---------------------------------------------------------------------------
-- An approval limit is a placeholder until the venue sets it (0150)
-- ---------------------------------------------------------------------------

begin;

select id as demo from organizations where name = 'Demo Kitchen' \gset

-- As seeded: nobody at the venue chose them.
update approval_policies set confirmed_at = null, confirmed_by_email = null where org_id = :'demo';

select t.expect_value($$
  select count(*)::text from approval_policies where org_id = '$$ || :'demo' || $$' and confirmed_at is null$$,
  'seeded tiers are placeholders', '6');

set local role authenticated;

select t.act_as('a0000000-0000-0000-0000-000000000004', 'staff@test.local');
select t.expect_refused($$
  update approval_policies set min_amount = 1 where document_type = 'REQUISITION' and min_amount = 5000000 $$,
  'somebody without Parameters cannot set a limit', 'Parameters');
select t.expect_refused($$ select public.confirm_approval_policies() $$,
  'nor confirm them', 'Parameters');

select t.act_as('a0000000-0000-0000-0000-000000000002', 'chef@test.local');

select t.expect_ok($$
  update approval_policies set min_amount = 7500000
   where document_type = 'REQUISITION' and min_amount = 5000000 $$,
  'a person with Parameters sets one tier');
select t.expect_value($$
  select confirmed_by_email from approval_policies
   where document_type = 'REQUISITION' and min_amount = 7500000$$,
  'and it is stamped as the venue''s own', 'chef@test.local');

select t.expect_ok($$
  update approval_policies set confirmed_at = null, confirmed_by_email = null
   where document_type = 'REQUISITION' and min_amount = 7500000 $$,
  'trying to clear a confirmation by hand');
select t.expect_value($$
  select (confirmed_at is not null)::text from approval_policies
   where document_type = 'REQUISITION' and min_amount = 7500000$$,
  'does not clear it', 'true');

select t.expect_value($$ select public.confirm_approval_policies()::text $$,
  'keeping the rest as they are confirms the other five', '5');
select t.expect_value($$
  select count(*)::text from approval_policies where confirmed_at is null$$,
  'and none is a placeholder now', '0');

rollback;
