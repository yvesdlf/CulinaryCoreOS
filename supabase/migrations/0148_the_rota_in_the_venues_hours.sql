-- ---------------------------------------------------------------------------
-- The rota in the venue's hours, open shifts taken, swaps that tell somebody
-- ---------------------------------------------------------------------------
-- P5.1 of docs/IMPLEMENTATION_CHECKLIST.md, against DOC1 Appendix H
-- (WFM-FUNC-002, WFM-FUNC-003). The gap list is docs/WORKFORCE_GAPS.md.
--
--   1. is_available compared a shift with stated availability in UTC. A
--      person available "09:00 to 17:00" means the venue's 09:00: in a venue
--      eight hours ahead of UTC, every day shift was noted as rostered against
--      availability, and a night shift could pass. It now reads the shift in
--      the timezone of the person's own venue.
--
--   2. An open shift (published, nobody on it) can be taken by a member of
--      staff: claim_open_shift. The rules that already guard any assignment
--      (certified, not on leave, not over the sheet) still apply, because
--      the claim is an ordinary update of the shift. The managers are told.
--
--   3. A swap tells somebody. Accepted, it waits on a manager, who is told;
--      decided, the people in it are told. Leave already did this (0027);
--      swaps, added in 0101, never did.
-- ---------------------------------------------------------------------------

alter type notification_kind add value if not exists 'SHIFT_SWAP_TO_DECIDE';
alter type notification_kind add value if not exists 'SHIFT_SWAP_DECIDED';
alter type notification_kind add value if not exists 'OPEN_SHIFT_TAKEN';

-- ── 1. availability in the venue's own hours ────────────────────────────────

create or replace function public.is_available(
  p_employee uuid, p_starts timestamptz, p_ends timestamptz
)
returns boolean
language sql stable security definer set search_path = ''
as $$
  with tz as (
    select coalesce(
      (select o.timezone from public.employees e
         join public.organizations o on o.id = e.org_id
        where e.id = p_employee), 'UTC') as name
  ),
  asked as (
    select (p_starts at time zone tz.name)::date as d,
           (p_starts at time zone tz.name)::time as t_from,
           (p_ends   at time zone tz.name)::time as t_to
      from tz
  ),
  specific as (
    select a.available, a.available_from, a.available_to
      from public.staff_availability a, asked
     where a.employee_id = p_employee and a.on_date = asked.d
     limit 1
  ),
  repeating as (
    select a.available, a.available_from, a.available_to
      from public.staff_availability a, asked
     where a.employee_id = p_employee
       and a.weekday = extract(dow from asked.d)::smallint
     limit 1
  ),
  chosen as (
    select * from specific
    union all
    select * from repeating where not exists (select 1 from specific)
  )
  select case
    when not exists (select 1 from chosen) then true   -- nothing said: available
    when not (select available from chosen limit 1) then false
    else coalesce(
      (select (c.available_from is null or asked.t_from >= c.available_from)
          and (c.available_to is null or asked.t_to <= c.available_to)
          -- A shift that runs past midnight is outside a same-day window.
          and (c.available_to is null or asked.t_to >= asked.t_from)
         from chosen c, asked limit 1), true)
  end;
$$;

-- ── 2. an open shift can be taken ───────────────────────────────────────────

create or replace function public.claim_open_shift(p_shift uuid)
returns void
language plpgsql security definer
set search_path = ''
as $$
declare
  me uuid := public.require_employee();
  s record;
  who text;
begin
  select * into s from public.shifts where id = p_shift for update;
  if s is null or s.org_id is distinct from public.auth_employee_org() then
    raise exception 'no such shift';
  end if;
  if s.employee_id is not null then
    raise exception 'that shift is already taken';
  end if;
  if s.status <> 'PUBLISHED' then
    raise exception 'only a published open shift can be taken';
  end if;
  if s.starts_at <= now() then
    raise exception 'that shift has already started';
  end if;

  -- An ordinary assignment: certification, leave and the sheet's rules on
  -- shifts apply exactly as if a manager had made it.
  update public.shifts
     set employee_id = me, updated_at = now(),
         notes = coalesce(nullif(btrim(notes), '') || ' — ', '') || 'Taken as an open shift.'
   where id = p_shift;

  select coalesce(nullif(btrim(e.first_name || ' ' || e.last_name), ''), 'Someone') into who
    from public.employees e where e.id = me;
  perform public.notify(
    s.org_id, 'OPEN_SHIFT_TAKEN', 'Open shift taken',
    who || ' took the open shift starting '
      || to_char(s.starts_at at time zone coalesce(public.venue_timezone(), 'UTC'), 'YYYY-MM-DD HH24:MI') || '.',
    'ADMIN', null, 'shift', s.id);
end $$;

-- A member of staff sees the venue's open shifts still to come, and nothing
-- else of anybody's rota: no names, because an open shift has none.
drop policy if exists shifts_open on public.shifts;
create policy shifts_open on public.shifts
  for select to authenticated
  using (employee_id is null and status = 'PUBLISHED' and starts_at > now()
         and org_id = public.auth_employee_org());

revoke all on function public.claim_open_shift(uuid) from public, anon;
grant execute on function public.claim_open_shift(uuid) to authenticated;

-- ── 3. a swap tells somebody ────────────────────────────────────────────────

create or replace function public.notify_swap_change()
returns trigger
language plpgsql security definer
set search_path = ''
as $$
declare starts text;
begin
  if new.status is not distinct from old.status then
    return null;
  end if;
  select to_char(s.starts_at at time zone coalesce(o.timezone, 'UTC'), 'YYYY-MM-DD HH24:MI') into starts
    from public.shifts s join public.organizations o on o.id = s.org_id
   where s.id = new.shift_id;

  if new.status = 'ACCEPTED' then
    perform public.notify(
      new.org_id, 'SHIFT_SWAP_TO_DECIDE', 'Shift swap to decide',
      'A swap of the shift starting ' || coalesce(starts, '?') || ' has been accepted and needs a manager.',
      'ADMIN', null, 'shift_swap_request', new.id);
  elsif new.status in ('APPROVED', 'REJECTED') then
    perform public.notify(
      new.org_id, 'SHIFT_SWAP_DECIDED', 'Shift swap ' || lower(new.status::text),
      'The swap of the shift starting ' || coalesce(starts, '?') || ' was ' || lower(new.status::text) || '.',
      'CHEF', null, 'shift_swap_request', new.id);
  end if;
  return null;
end $$;

drop trigger if exists shift_swap_requests_notify on public.shift_swap_requests;
create trigger shift_swap_requests_notify
  after update on public.shift_swap_requests
  for each row execute function public.notify_swap_change();
