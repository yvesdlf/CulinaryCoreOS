-- ---------------------------------------------------------------------------
-- From an approved hiring request to an employee, decided by people (0149)
-- ---------------------------------------------------------------------------
-- Invented people only. One approved request for one cook; one candidate is
-- taken through to hired, another is not selected and later erased.
-- ---------------------------------------------------------------------------

begin;

select id as demo from organizations where name = 'Demo Kitchen' \gset

insert into hiring_requests (id, org_id, reference, department_id, business_unit_id, reason, headcount, status, decided_by_email)
select 'b0000000-0000-4000-8000-000000880001', :'demo', 'T88-HR-1',
       (select id from departments where org_id = :'demo' limit 1),
       (select id from business_units where org_id = :'demo' and code = 'KITCHEN'),
       'a cook left', 1, 'APPROVED', 'chef@venue.test';
insert into hiring_requests (id, org_id, reference, department_id, business_unit_id, reason, headcount, status, decided_by_email)
select 'b0000000-0000-4000-8000-000000880002', :'demo', 'T88-HR-DRAFT',
       (select id from departments where org_id = :'demo' limit 1),
       (select id from business_units where org_id = :'demo' and code = 'KITCHEN'),
       'maybe', 1, 'DRAFT', null;

-- Another venue, with a candidate of its own. Its hiring rules are not under
-- test here, so the rows are placed directly.
insert into organizations (id, name, slug) values
  ('b0000000-0000-4000-8000-000000880099', 'T88 Other Venue', 't88-other-venue');
alter table hiring_requests disable trigger user;
alter table candidates disable trigger user;
insert into hiring_requests (id, org_id, reference, department_id, business_unit_id, reason, status)
select 'b0000000-0000-4000-8000-000000880098', 'b0000000-0000-4000-8000-000000880099', 'T88-OTHER',
       (select id from departments where org_id = :'demo' limit 1),
       (select id from business_units where org_id = :'demo' and code = 'KITCHEN'), 'theirs', 'APPROVED';
insert into candidates (org_id, hiring_request_id, full_name)
values ('b0000000-0000-4000-8000-000000880099', 'b0000000-0000-4000-8000-000000880098', 'Their Candidate');
alter table hiring_requests enable trigger user;
alter table candidates enable trigger user;

select '── nothing moves a candidate but a person ───────────────────────';

-- No signed-in caller: a job, a script, a service key.
insert into candidates (id, org_id, hiring_request_id, full_name, email)
values ('b0000000-0000-4000-8000-000000880010', :'demo', 'b0000000-0000-4000-8000-000000880001',
        'Test Candidate One', 't88-one@example.invalid'),
       ('b0000000-0000-4000-8000-000000880011', :'demo', 'b0000000-0000-4000-8000-000000880001',
        'Test Candidate Two', 't88-two@example.invalid');

select t.expect_refused($$
  update candidates set stage = 'NOT_SELECTED', decision_reason = 'score below 60'
   where id = 'b0000000-0000-4000-8000-000000880010' $$,
  'no automatic rejection: without a person the stage does not move', 'never automatically');

set local role authenticated;
select t.act_as('a0000000-0000-0000-0000-000000000002', 'chef@test.local');

select t.expect_refused($$
  insert into candidates (org_id, hiring_request_id, full_name)
  values ((select org_id from hiring_requests where reference = 'T88-HR-DRAFT'),
          'b0000000-0000-4000-8000-000000880002', 'Test Candidate Three') $$,
  'a candidate is taken only against an approved request', 'approved hiring request');

select t.expect_refused($$
  update candidates set stage = 'OFFER' where id = 'b0000000-0000-4000-8000-000000880010' $$,
  'stages are not skipped', 'cannot go from applied to offer');

select t.expect_refused($$
  update candidates set stage = 'NOT_SELECTED' where id = 'b0000000-0000-4000-8000-000000880011' $$,
  'not selecting somebody must say why', 'must say why');

update candidates set stage = 'NOT_SELECTED', decision_reason = 'chose another candidate'
 where id = 'b0000000-0000-4000-8000-000000880011';

select t.expect_value($$
  select stage_changed_by_email || ' ' || (retain_until > current_date)::text
    from candidates where id = 'b0000000-0000-4000-8000-000000880011'$$,
  'the decision is stamped with who, and given a retention date', 'chef@test.local true');

select t.expect_refused($$
  update candidates set stage = 'SCREENING' where id = 'b0000000-0000-4000-8000-000000880011' $$,
  'a closed stage is final', 'cannot go from not_selected');

select t.expect_value($$
  select count(*)::text from candidates where full_name = 'Their Candidate'$$,
  'another venue''s candidates are invisible', '0');

select '── screening, interview, offer, hire ────────────────────────────';

update candidates set stage = 'SCREENING' where id = 'b0000000-0000-4000-8000-000000880010';
update candidates set stage = 'INTERVIEW' where id = 'b0000000-0000-4000-8000-000000880010';
insert into candidate_interviews (candidate_id, scheduled_at, interviewer_email, outcome, notes)
values ('b0000000-0000-4000-8000-000000880010', now() - interval '1 day', 'chef@test.local',
        'PROCEED', 'good knife skills');

select t.expect_value($$
  select stage::text from candidates where id = 'b0000000-0000-4000-8000-000000880010'$$,
  'an interview''s outcome is advice: it moves nothing', 'INTERVIEW');

select t.expect_refused($$
  insert into candidate_offers (candidate_id, start_date, monthly_salary)
  values ('b0000000-0000-4000-8000-000000880010', current_date + 14, 9000000) $$,
  'no offer before the offer stage', 'offer stage');

update candidates set stage = 'OFFER' where id = 'b0000000-0000-4000-8000-000000880010';
insert into candidate_offers (id, candidate_id, start_date, monthly_salary)
values ('b0000000-0000-4000-8000-000000880020', 'b0000000-0000-4000-8000-000000880010',
        current_date + 14, 9000000);

select t.expect_refused($$
  select public.hire_candidate('b0000000-0000-4000-8000-000000880010', 'T88-001') $$,
  'no hire without an accepted offer', 'no accepted offer');

select t.expect_refused($$
  update candidates set stage = 'HIRED' where id = 'b0000000-0000-4000-8000-000000880010' $$,
  'nor by setting the stage directly', 'hire_candidate');

update candidate_offers set status = 'ACCEPTED' where id = 'b0000000-0000-4000-8000-000000880020';

select public.hire_candidate('b0000000-0000-4000-8000-000000880010', 'T88-001') as emp \gset

select t.expect_value($$
  select e.first_name || '|' || e.last_name || '|' || e.work_email || '|' || e.started_on::text
         || '|' || b.code
    from employees e join business_units b on b.id = e.business_unit_id
   where e.id = '$$ || :'emp' || $$'$$,
  'the employee is made from the candidate, the offer and the request',
  'Test Candidate|One|t88-one@example.invalid|' || (current_date + 14)::text || '|KITCHEN');

select t.expect_value($$
  select stage::text || ' ' || (full_name is null and email is null)::text
    from candidates where id = 'b0000000-0000-4000-8000-000000880010'$$,
  'the candidate is hired, and their details now live on the staff record only', 'HIRED true');

select t.expect_value($$
  select status::text from hiring_requests where id = 'b0000000-0000-4000-8000-000000880001'$$,
  'and the request is filled', 'FILLED');

select '── who may see it, and erasure ──────────────────────────────────';

select t.act_as('a0000000-0000-0000-0000-000000000004', 'staff@test.local');
select t.expect_value($$
  select ((select count(*) from candidates) + (select count(*) from candidate_interviews)
        + (select count(*) from candidate_offers))::text$$,
  'somebody without People sees no candidates, interviews or offers', '0');

select t.act_as('a0000000-0000-0000-0000-000000000002', 'chef@test.local');
select t.expect_refused($$
  select public.erase_candidate('b0000000-0000-4000-8000-000000880011', 'DSR-1') $$,
  'only an owner erases a candidate', 'only an owner');

select t.act_as('a0000000-0000-0000-0000-000000000001', 'owner@test.local');
select t.expect_refused($$
  select public.erase_candidate('b0000000-0000-4000-8000-000000880011', ' ') $$,
  'citing the request it answers', 'request reference');
select t.expect_refused($$
  select public.erase_candidate('b0000000-0000-4000-8000-000000880010', 'DSR-1') $$,
  'a hired candidate is erased as staff', 'anonymise_person');

select public.erase_candidate('b0000000-0000-4000-8000-000000880011', 'DSR-1');

select t.expect_value($$
  select coalesce(full_name, '-') || ' ' || coalesce(email, '-') || ' ' || stage::text
         || ' ' || decision_reason
    from candidates where id = 'b0000000-0000-4000-8000-000000880011'$$,
  'the person is gone, the shape of the record stays', '- - NOT_SELECTED (erased)');

select t.expect_refused($$
  update candidates set full_name = 'Back again' where id = 'b0000000-0000-4000-8000-000000880011' $$,
  'and cannot be filled in again', 'erased candidate');

select t.expect_value($$
  select action || ' ' || request_ref from privacy_actions where subject like 'candidate %'$$,
  'the erasure is on the record', 'ERASE_CANDIDATE DSR-1');

reset role;
select t.expect_value($$
  select (has_table_privilege('anon', 'public.candidates', 'select')
       or has_function_privilege('anon', 'public.hire_candidate(uuid,text)', 'execute')
       or has_function_privilege('anon', 'public.erase_candidate(uuid,text)', 'execute'))::text$$,
  'a signed-out caller is granted none of it', 'false');
select t.expect_guarded('candidates', 'PEOPLE');
select t.expect_guarded('candidate_interviews', 'PEOPLE');
select t.expect_guarded('candidate_offers', 'PEOPLE');

rollback;
