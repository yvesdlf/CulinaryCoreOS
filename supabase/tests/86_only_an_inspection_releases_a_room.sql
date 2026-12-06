-- ---------------------------------------------------------------------------
-- Only a passing inspection makes a room sellable (0147)
-- ---------------------------------------------------------------------------
-- A room of this file's own. A person with Housekeeping write access tries
-- the direct update that used to work, before and after a failed inspection;
-- a passing inspection still releases the room; an urgent job still holds it.
-- ---------------------------------------------------------------------------

begin;

select id as demo from organizations where name = 'Demo Kitchen' \gset

insert into locations (id, org_id, code, name, kind) values
  ('b0000000-0000-4000-8000-000000860001', :'demo', 'T86-R1', 'T86 room', 'GUEST_ROOM');
insert into rooms (id, org_id, location_id, room_type_id, room_number, state, occupancy)
select 'b0000000-0000-4000-8000-000000860010', :'demo', 'b0000000-0000-4000-8000-000000860001',
       (select id from room_types where org_id = :'demo' and code = 'VILLA'), '8601', 'CLEAN', 'VACANT';
insert into housekeeping_tasks (id, org_id, room_id, kind, standard_minutes, status)
values ('b0000000-0000-4000-8000-000000860020', :'demo', 'b0000000-0000-4000-8000-000000860010',
        'DEPARTURE', 30, 'DONE');

set local role authenticated;
select t.act_as('a0000000-0000-0000-0000-000000000002', 'chef@test.local');

select '── INSPECTED is not something you can just say ──────────────────';

select t.expect_refused($$
  update rooms set state = 'INSPECTED' where room_number = '8601' $$,
  'a direct update to inspected is refused', 'passing inspection');

select t.expect_value($$
  select state::text from rooms where room_number = '8601'$$,
  'and the room is still only clean', 'CLEAN');

insert into housekeeping_inspections (org_id, task_id, passed, findings)
values (:'demo', 'b0000000-0000-4000-8000-000000860020', false, 'hair in the shower');

select t.expect_value($$
  select state::text from rooms where room_number = '8601'$$,
  'a failed inspection sends it back', 'DIRTY');

select t.expect_refused($$
  update rooms set state = 'INSPECTED' where room_number = '8601' $$,
  'and a failed room cannot be waved through', 'passing inspection');

select '── the one door: a passing inspection ───────────────────────────';

update housekeeping_tasks set status = 'DONE' where id = 'b0000000-0000-4000-8000-000000860020';
update rooms set state = 'CLEAN' where room_number = '8601';
insert into housekeeping_inspections (org_id, task_id, passed, score)
values (:'demo', 'b0000000-0000-4000-8000-000000860020', true, 92);

select t.expect_value($$
  select state::text from rooms where room_number = '8601'$$,
  'a pass releases the room', 'INSPECTED');

select t.expect_value($$
  select coalesce(current_setting('ccos.room_released_by_inspection', true), '')$$,
  'and the release does not linger for the rest of the transaction', '');

select t.expect_ok($$
  update rooms set occupancy = 'ARRIVAL' where room_number = '8601' $$,
  'an inspected room can still be edited otherwise');

select '── an urgent job still holds the room ───────────────────────────';

update rooms set state = 'DIRTY' where room_number = '8601';
insert into work_orders (org_id, title, location_id, priority, raised_by_email)
values (:'demo', 'T86 leak', 'b0000000-0000-4000-8000-000000860001', 'HIGH', 'chef@test.local');

select t.expect_refused($$
  update rooms set state = 'CLEAN' where room_number = '8601' $$,
  'an open high-priority job blocks clean', 'open high job');

select t.expect_refused($$
  insert into housekeeping_inspections (org_id, task_id, passed, score)
  values ((select org_id from rooms where room_number = '8601'),
          'b0000000-0000-4000-8000-000000860020', true, 99) $$,
  'and even a passing inspection cannot release it', 'open high job');

rollback;
