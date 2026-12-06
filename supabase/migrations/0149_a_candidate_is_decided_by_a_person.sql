-- ---------------------------------------------------------------------------
-- From an approved hiring request to an employee, decided by people
-- ---------------------------------------------------------------------------
-- P5.2 of docs/IMPLEMENTATION_CHECKLIST.md. Before this, a hiring request
-- (0036) could be approved and then nothing: who applied, who was seen, what
-- was offered and who started lived in somebody's inbox.
--
--   candidates            one person applying against one approved request.
--                         Stages: APPLIED → SCREENING → INTERVIEW → OFFER →
--                         HIRED, or NOT_SELECTED / WITHDRAWN from any open
--                         stage. A closed stage is final.
--   candidate_interviews  who saw them, when, and what they thought. An
--                         interview's outcome is advice: it moves nothing.
--   candidate_offers      what was offered, and whether it was accepted.
--
-- Screening stays human. Every change of stage must be made by a signed-in
-- person, and is stamped with who. A job, a script or a service key (no
-- signed-in caller) cannot move a candidate at all, so nothing can hire or
-- reject on its own. "Not selected" must say why.
--
-- Hiring is one function, hire_candidate. It needs an accepted offer, creates
-- the employee under the same People rules as any new starter, and fills the
-- request when its headcount is met. On hiring, the candidate's contact
-- details move to the employee record and leave the candidate row, so the
-- one erasure path for staff (anonymise_person, 0080) covers them.
--
-- Candidate data is personal data:
--   - A candidate who is not hired gets a retention date: six months after
--     the decision. This is a placeholder until the owner sets the venue's
--     policy. candidates_to_erase lists the people past it.
--   - erase_candidate (owner only, citing the request it answers) clears the
--     name, contact details and every free-text note, keeps the shape of the
--     record (stage, dates, offer amounts) for the venue's own statistics,
--     and is written to privacy_actions like every other erasure.
--
-- All of it is gated on the People section, venue by venue.
-- ---------------------------------------------------------------------------

create type candidate_stage as enum (
  'APPLIED', 'SCREENING', 'INTERVIEW', 'OFFER', 'HIRED', 'NOT_SELECTED', 'WITHDRAWN');

create table public.candidates (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.organizations(id) on delete cascade,
  hiring_request_id uuid not null references public.hiring_requests(id) on delete restrict,

  -- Null once hired (the employee record holds them) or erased.
  full_name text,
  email text,
  phone text,
  source text,
  notes text,

  stage candidate_stage not null default 'APPLIED',
  stage_changed_at timestamptz not null default now(),
  stage_changed_by_email text,
  decision_reason text,

  employee_id uuid references public.employees(id) on delete set null,
  retain_until date,
  erased_at timestamptz,

  created_at timestamptz not null default now(),
  created_by_email text default (auth.jwt() ->> 'email'),
  updated_at timestamptz not null default now(),

  constraint candidates_named check (full_name is not null or employee_id is not null or erased_at is not null),
  constraint candidates_hired_is_an_employee check ((stage = 'HIRED') = (employee_id is not null))
);
create index candidates_request on public.candidates (hiring_request_id);

create type interview_outcome as enum ('PENDING', 'PROCEED', 'DO_NOT_PROCEED');

create table public.candidate_interviews (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.organizations(id) on delete cascade,
  candidate_id uuid not null references public.candidates(id) on delete cascade,
  scheduled_at timestamptz not null,
  interviewer_email text,
  outcome interview_outcome not null default 'PENDING',
  notes text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index candidate_interviews_candidate on public.candidate_interviews (candidate_id);

create type offer_status as enum ('DRAFT', 'SENT', 'ACCEPTED', 'DECLINED', 'WITHDRAWN');

create table public.candidate_offers (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.organizations(id) on delete cascade,
  candidate_id uuid not null references public.candidates(id) on delete cascade,
  start_date date not null,
  monthly_salary numeric(18, 5) check (monthly_salary is null or monthly_salary >= 0),
  status offer_status not null default 'DRAFT',
  decided_at timestamptz,
  created_at timestamptz not null default now(),
  created_by_email text default (auth.jwt() ->> 'email'),
  updated_at timestamptz not null default now()
);
-- One live offer per candidate; a declined or withdrawn one can be replaced.
create unique index candidate_offers_one_live
  on public.candidate_offers (candidate_id) where status in ('DRAFT', 'SENT', 'ACCEPTED');

-- ── who may see and write it: People, venue by venue ────────────────────────

do $$
declare t text;
begin
  foreach t in array array['candidates', 'candidate_interviews', 'candidate_offers'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format($p$create policy %I on public.%I for select to authenticated
                     using (public.can_read_section('PEOPLE', org_id))$p$, t || '_read', t);
    execute format($p$create policy %I on public.%I for insert to authenticated
                     with check (public.auth_can_write(org_id))$p$, t || '_insert', t);
    execute format($p$create policy %I on public.%I for update to authenticated
                     using (public.auth_can_write(org_id)) with check (public.auth_can_write(org_id))$p$,
                   t || '_update', t);
    -- No delete: a candidate leaves by erasure, which keeps the record's shape.
    execute format('revoke all on public.%I from anon', t);
    execute format('grant select, insert, update on public.%I to authenticated', t);
    execute format($g$create trigger %I before insert or update or delete on public.%I
                     for each row execute function public.require_section_write('PEOPLE')$g$,
                   t || '_section_guard', t);
    execute format('create trigger %I before insert on public.%I for each row execute function public.set_org_id()',
                   t || '_set_org', t);
    delete from public.section_read_rules where table_name = t;
    insert into public.section_read_rules (table_name, section_code) values (t, 'PEOPLE');
  end loop;
end $$;

-- ── the rules of a candidate ────────────────────────────────────────────────

create or replace function public.enforce_candidate()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  req record;
  allowed boolean;
begin
  if tg_op = 'INSERT' then
    select * into req from public.hiring_requests where id = new.hiring_request_id;
    if req is null or req.org_id <> new.org_id then
      raise exception 'no such hiring request';
    end if;
    if req.status <> 'APPROVED' then
      raise exception 'candidates are taken against an approved hiring request; % is %',
        req.reference, lower(req.status::text);
    end if;
    if new.stage <> 'APPLIED' then
      raise exception 'a candidate starts as applied';
    end if;
    if coalesce(btrim(new.full_name), '') = '' then
      raise exception 'a candidate needs a name';
    end if;
    new.stage_changed_by_email := auth.jwt() ->> 'email';
    return new;
  end if;

  -- An erased candidate stays erased.
  if old.erased_at is not null and (new.full_name is not null or new.email is not null
       or new.phone is not null or new.notes is not null) then
    raise exception 'an erased candidate cannot be filled in again';
  end if;

  if new.stage is distinct from old.stage then
    -- The guarantee: nothing moves a candidate but a person.
    if auth.uid() is null then
      raise exception 'a candidate''s stage is changed by a person, never automatically';
    end if;

    allowed := case old.stage
      when 'APPLIED'   then new.stage in ('SCREENING', 'NOT_SELECTED', 'WITHDRAWN')
      when 'SCREENING' then new.stage in ('INTERVIEW', 'NOT_SELECTED', 'WITHDRAWN')
      when 'INTERVIEW' then new.stage in ('OFFER', 'NOT_SELECTED', 'WITHDRAWN')
      when 'OFFER'     then new.stage in ('HIRED', 'NOT_SELECTED', 'WITHDRAWN')
      else false end;
    if not allowed then
      raise exception 'a candidate cannot go from % to %',
        lower(old.stage::text), lower(replace(new.stage::text, '_', ' '));
    end if;

    if new.stage = 'NOT_SELECTED' and coalesce(btrim(new.decision_reason), '') = '' then
      raise exception 'not selecting somebody must say why'
        using hint = 'The reason is kept with the record, for the candidate and for the venue.';
    end if;
    if new.stage = 'HIRED' and current_setting('ccos.hiring_candidate', true) is distinct from new.id::text then
      raise exception 'a candidate is hired through hire_candidate, which creates their staff record';
    end if;

    new.stage_changed_at := now();
    new.stage_changed_by_email := auth.jwt() ->> 'email';
    if new.stage in ('NOT_SELECTED', 'WITHDRAWN') then
      -- Placeholder policy: six months after the decision.
      new.retain_until := coalesce(new.retain_until, (now() + interval '6 months')::date);
    end if;
  end if;

  new.updated_at := now();
  return new;
end $$;

create trigger candidates_enforce
  before insert or update on public.candidates
  for each row execute function public.enforce_candidate();

create or replace function public.enforce_candidate_offer()
returns trigger
language plpgsql
set search_path = ''
as $$
declare st public.candidate_stage;
begin
  select c.stage into st from public.candidates c where c.id = new.candidate_id;
  if tg_op = 'INSERT' and st is distinct from 'OFFER' then
    raise exception 'an offer is made to a candidate at the offer stage';
  end if;
  if tg_op = 'UPDATE' and new.status is distinct from old.status then
    if old.status in ('ACCEPTED', 'DECLINED', 'WITHDRAWN') then
      raise exception 'that offer is already %', lower(old.status::text);
    end if;
    if new.status in ('ACCEPTED', 'DECLINED') then
      new.decided_at := now();
    end if;
  end if;
  new.updated_at := now();
  return new;
end $$;

create trigger candidate_offers_enforce
  before insert or update on public.candidate_offers
  for each row execute function public.enforce_candidate_offer();

-- ── hiring: the one way to HIRED ────────────────────────────────────────────

/*
 * Invoker rights: creating the employee goes through the employees table's
 * own People guard, so whoever may not add a member of staff may not hire.
 */
create or replace function public.hire_candidate(p_candidate uuid, p_employee_number text)
returns uuid
language plpgsql
set search_path = ''
as $$
declare
  c record;
  req record;
  offer record;
  first text;
  last text;
  emp uuid;
  hired integer;
begin
  select * into c from public.candidates where id = p_candidate;
  if c is null then
    raise exception 'no such candidate';
  end if;
  if c.stage <> 'OFFER' then
    raise exception 'only a candidate at the offer stage can be hired';
  end if;
  select * into offer from public.candidate_offers
   where candidate_id = p_candidate and status = 'ACCEPTED';
  if offer is null then
    raise exception 'there is no accepted offer';
  end if;
  if coalesce(btrim(p_employee_number), '') = '' then
    raise exception 'the new member of staff needs an employee number';
  end if;
  select * into req from public.hiring_requests where id = c.hiring_request_id;

  -- "Ana Maria Silva" → first "Ana Maria", last "Silva"; one word is both.
  first := btrim(regexp_replace(btrim(c.full_name), '\s+\S+$', ''));
  last := coalesce(substring(btrim(c.full_name) from '(\S+)$'), btrim(c.full_name));
  if first = '' or first = btrim(c.full_name) then first := btrim(c.full_name); end if;

  insert into public.employees
    (org_id, employee_number, first_name, last_name, work_email,
     business_unit_id, job_role_id, employment_type, started_on, employment_status)
  values (c.org_id, btrim(p_employee_number), first, last, c.email,
          req.business_unit_id, req.job_role_id, req.employment_type, offer.start_date, 'ACTIVE')
  returning id into emp;

  perform set_config('ccos.hiring_candidate', p_candidate::text, true);
  update public.candidates
     set stage = 'HIRED', employee_id = emp,
         full_name = null, email = null, phone = null
   where id = p_candidate;
  perform set_config('ccos.hiring_candidate', '', true);

  select count(*) into hired from public.candidates
   where hiring_request_id = c.hiring_request_id and stage = 'HIRED';
  if hired >= req.headcount then
    update public.hiring_requests set status = 'FILLED', updated_at = now()
     where id = c.hiring_request_id and status = 'APPROVED';
  end if;

  return emp;
end $$;

revoke all on function public.hire_candidate(uuid, text) from public, anon;
grant execute on function public.hire_candidate(uuid, text) to authenticated;

-- ── retention and erasure ───────────────────────────────────────────────────

create or replace view public.candidates_to_erase
with (security_invoker = true) as
select c.id, c.org_id, c.hiring_request_id, c.stage, c.stage_changed_at, c.retain_until
  from public.candidates c
 where c.erased_at is null and c.employee_id is null
   and c.retain_until is not null and c.retain_until < current_date;

revoke all on public.candidates_to_erase from anon;
grant select on public.candidates_to_erase to authenticated;

alter table public.privacy_actions drop constraint privacy_actions_action_check;
alter table public.privacy_actions add constraint privacy_actions_action_check
  check (action in ('ANONYMISE_PERSON', 'DELETE_SICK_NOTE', 'ERASE_CANDIDATE'));

create or replace function public.erase_candidate(p_candidate uuid, p_request_ref text)
returns void
language plpgsql security definer
set search_path = ''
as $$
declare
  c record;
  n_interviews integer;
begin
  select * into c from public.candidates where id = p_candidate;
  if c is null then
    raise exception 'no such candidate';
  end if;
  if not public.auth_is_owner(c.org_id) then
    raise exception 'only an owner can erase a candidate' using errcode = '42501';
  end if;
  if coalesce(btrim(p_request_ref), '') = '' then
    raise exception 'a request reference is required: the record must say what this answered';
  end if;
  if c.employee_id is not null then
    raise exception 'this candidate was hired: erase the member of staff instead (anonymise_person)';
  end if;
  if c.erased_at is not null then
    raise exception 'this candidate was already erased';
  end if;

  update public.candidates
     set full_name = null, email = null, phone = null, notes = null, source = null,
         decision_reason = case when decision_reason is null then null else '(erased)' end,
         erased_at = now()
   where id = p_candidate;
  update public.candidate_interviews set notes = null where candidate_id = p_candidate;
  get diagnostics n_interviews = row_count;

  insert into public.privacy_actions (org_id, action, subject, request_ref, rows_touched, done_by)
  values (c.org_id, 'ERASE_CANDIDATE', 'candidate ' || p_candidate::text, btrim(p_request_ref),
          jsonb_build_object('candidates', 1, 'candidate_interviews', n_interviews), auth.uid());
end $$;

revoke all on function public.erase_candidate(uuid, text) from public, anon;
grant execute on function public.erase_candidate(uuid, text) to authenticated;
