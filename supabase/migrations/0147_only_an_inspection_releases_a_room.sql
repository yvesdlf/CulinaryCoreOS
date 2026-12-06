-- ---------------------------------------------------------------------------
-- Only a passing inspection makes a room sellable
-- ---------------------------------------------------------------------------
-- P4.2 of docs/IMPLEMENTATION_CHECKLIST.md: which room-release rules does the
-- database hold, and which only the screen?
--
-- Held by the database since 0056, and tested in 03:
--   - a room with an open EMERGENCY or HIGH work order cannot become CLEAN or
--     INSPECTED (enforce_room_release);
--   - the attendant cannot inspect the room they cleaned, and a failed
--     inspection must say what is wrong (enforce_housekeeping_inspection);
--   - a failed inspection sends the room back to DIRTY
--     (apply_housekeeping_inspection).
--
-- Held only by the screen, until this migration:
--   - INSPECTED, the state that means "may be sold", was only ever set by the
--     inspection trigger *because the screen offers no other way*. Anyone who
--     may write Housekeeping could set it with one direct update, without an
--     inspection, including straight after a failed one.
--
-- Now a room becomes INSPECTED only in the same transaction as a passing
-- inspection of it. The inspection trigger says so with a transaction-local
-- setting naming the room; the setting cannot be reached through the API
-- (set_config is not an exposed function), and it ends with the transaction.
--
-- A write with no signed-in caller (the seed files, a migration, the service
-- role) is not a person releasing a room and is not held to this.
-- ---------------------------------------------------------------------------

create or replace function public.apply_housekeeping_inspection()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare room uuid;
begin
  select t.room_id into room from public.housekeeping_tasks t where t.id = new.task_id;

  update public.housekeeping_tasks
     set status = case when new.passed
                       then 'INSPECTED'::public.housekeeping_task_status
                       else 'REJECTED'::public.housekeeping_task_status end,
         updated_at = now()
   where id = new.task_id;

  if room is not null then
    -- The one door to INSPECTED: this room, this transaction, this pass.
    if new.passed then
      perform set_config('ccos.room_released_by_inspection', room::text, true);
    end if;
    update public.rooms
       set state = case when new.passed
                        then 'INSPECTED'::public.housekeeping_state
                        else 'DIRTY'::public.housekeeping_state end,
           state_changed_at = now(),
           state_changed_by_email = new.inspector_email,
           updated_at = now()
     where id = room;
    perform set_config('ccos.room_released_by_inspection', '', true);
  end if;
  return new;
end;
$$;

create or replace function public.enforce_inspected_by_inspection()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.state <> 'INSPECTED'
     or (tg_op = 'UPDATE' and old.state = 'INSPECTED')
     or auth.uid() is null then
    return new;
  end if;
  if coalesce(current_setting('ccos.room_released_by_inspection', true), '') <> new.id::text then
    raise exception 'room % can only be marked inspected by recording a passing inspection',
      new.room_number
      using hint = 'Inspect the room: a pass makes it sellable, a failure sends it back.';
  end if;
  return new;
end;
$$;

drop trigger if exists rooms_inspected_by_inspection on public.rooms;
create trigger rooms_inspected_by_inspection
  before insert or update of state on public.rooms
  for each row execute function public.enforce_inspected_by_inspection();
