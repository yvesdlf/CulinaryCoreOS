-- ---------------------------------------------------------------------------
-- The rota in the venue's hours; open shifts taken; swaps tell somebody (0148)
-- ---------------------------------------------------------------------------

begin;

select id as demo from organizations where name = 'Demo Kitchen' \gset
select id as t1 from employees where employee_number = 'T-1' and org_id = :'demo' \gset
select id as t2 from employees where employee_number = 'T-2' and org_id = :'demo' \gset

-- A portal user: an employee, not a back-office member (as in test 30).
insert into employees (id, org_id, employee_number, first_name, last_name, work_email, employment_status)
values ('b0000000-0000-4000-8000-000000870099', :'demo', 'T-87', 'Olive', 'Open',
        'open87@test.local', 'ACTIVE');
insert into auth.users (id, email, instance_id, aud, role, email_confirmed_at)
values ('a0000000-0000-0000-0000-0000000087b1', 'open87@test.local',
        '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', now());

select '── availability is the venue''s 09:00, not UTC''s ────────────────';

-- A venue eight hours ahead of UTC. T-2 is available 09:00 to 17:00 on a
-- Tuesday, in the venue's hours.
update organizations set timezone = 'Asia/Makassar' where id = :'demo';
insert into staff_availability (org_id, employee_id, weekday, available, available_from, available_to)
values (:'demo', :'t2', 2, true, time '09:00', time '17:00');

select t.expect_value($$
  select public.is_available('$$ || :'t2' || $$',
    timestamptz '2026-11-10 09:00+08', timestamptz '2026-11-10 17:00+08')::text$$,
  'a 09:00 to 17:00 shift in the venue''s hours is within it', 'true');

select t.expect_value($$
  select public.is_available('$$ || :'t2' || $$',
    timestamptz '2026-11-10 09:00+00', timestamptz '2026-11-10 17:00+00')::text$$,
  'one at 17:00 to 01:00 venue time is not', 'false');

select t.expect_value($$
  select public.is_available('$$ || :'t2' || $$',
    timestamptz '2026-11-10 07:00+08', timestamptz '2026-11-10 15:00+08')::text$$,
  'nor one that starts before the window', 'false');

update organizations set timezone = 'UTC' where id = :'demo';

select '── an open shift can be taken ───────────────────────────────────';

insert into shifts (id, org_id, employee_id, starts_at, ends_at, status) values
  ('b0000000-0000-4000-8000-000000870001', :'demo', null, now() + interval '2 days',
   now() + interval '2 days 6 hours', 'PUBLISHED'),
  ('b0000000-0000-4000-8000-000000870002', :'demo', null, now() + interval '3 days',
   now() + interval '3 days 6 hours', 'DRAFT'),
  ('b0000000-0000-4000-8000-000000870003', :'demo', :'t1', now() + interval '4 days',
   now() + interval '4 days 6 hours', 'PUBLISHED');

set local role authenticated;
select t.act_as('a0000000-0000-0000-0000-0000000087b1', 'open87@test.local');

select t.expect_value($$
  select string_agg(right(id::text, 1), ',' order by id) from shifts
   where id::text like 'b0000000-0000-4000-8000-00000087000%'$$,
  'staff see the published open shift, not the draft nor somebody else''s', '1');

select t.expect_ok($$
  select public.claim_open_shift('b0000000-0000-4000-8000-000000870001') $$,
  'a member of staff takes a published open shift');

reset role;
select t.expect_value($$
  select (employee_id = 'b0000000-0000-4000-8000-000000870099')::text from shifts
   where id = 'b0000000-0000-4000-8000-000000870001'$$,
  'and it is theirs', 'true');
select t.expect_value($$
  select count(*)::text from notifications
   where kind = 'OPEN_SHIFT_TAKEN' and entity_id = 'b0000000-0000-4000-8000-000000870001'$$,
  'and the managers are told', '1');

set local role authenticated;
select t.act_as('a0000000-0000-0000-0000-0000000087b1', 'open87@test.local');

select t.expect_refused($$
  select public.claim_open_shift('b0000000-0000-4000-8000-000000870001') $$,
  'it cannot be taken twice', 'already taken');
select t.expect_refused($$
  select public.claim_open_shift('b0000000-0000-4000-8000-000000870002') $$,
  'a draft is not on offer', 'only a published');
select t.expect_refused($$
  select public.claim_open_shift('b0000000-0000-4000-8000-000000870003') $$,
  'nor somebody else''s shift', 'already taken');

select t.act_as('a0000000-0000-0000-0000-000000000001', 'owner@test.local');
select t.expect_refused($$
  select public.claim_open_shift('b0000000-0000-4000-8000-000000870002') $$,
  'a login with no staff record cannot take a shift', 'no staff record');

reset role;
select t.expect_value($$
  select has_function_privilege('anon', 'public.claim_open_shift(uuid)', 'execute')::text$$,
  'a signed-out caller is not granted it', 'false');

select '── a swap tells somebody ────────────────────────────────────────';

insert into shift_swap_requests (id, org_id, shift_id, from_employee_id, reason)
values ('b0000000-0000-4000-8000-000000870010', :'demo',
        'b0000000-0000-4000-8000-000000870003', :'t1', 'family');

set local role authenticated;
select t.act_as('a0000000-0000-0000-0000-000000000002', 'chef@test.local');
update shift_swap_requests set to_employee_id = :'t2', status = 'ACCEPTED'
 where id = 'b0000000-0000-4000-8000-000000870010';
update shift_swap_requests set status = 'APPROVED'
 where id = 'b0000000-0000-4000-8000-000000870010';

reset role;
select t.expect_value($$
  select string_agg(kind::text || '>' || audience_role::text, ' ' order by created_at, kind)
    from notifications where entity_id = 'b0000000-0000-4000-8000-000000870010'$$,
  'accepted, a manager is asked; decided, the staff are told',
  'SHIFT_SWAP_TO_DECIDE>ADMIN SHIFT_SWAP_DECIDED>CHEF');

rollback;
