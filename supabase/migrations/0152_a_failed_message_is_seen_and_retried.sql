-- ---------------------------------------------------------------------------
-- A message that failed is seen, and can be tried again, once
-- ---------------------------------------------------------------------------
-- P7.1 of docs/IMPLEMENTATION_CHECKLIST.md. After five attempts the outbox
-- marks a delivery FAILED and stops (0070), which is right: a message nobody
-- can deliver should stop using the queue. But Settings only counted them.
-- Nobody could see which messages failed, why, or send them again once the
-- cause was fixed (a wrong number, an expired token).
--
--   failed_deliveries   each FAILED delivery: what it was about, where it was
--                       going, how many attempts, the last error. Read under
--                       the Messaging section, venue by venue.
--   retry_delivery(id)  puts one FAILED delivery back in the queue with fresh
--                       attempts. It does nothing to a delivery that is not
--                       FAILED, so a double click or a second person retrying
--                       the same message cannot send it twice. The retry is
--                       stamped into last_error, so the record says who
--                       retried and that the earlier failure happened.
-- ---------------------------------------------------------------------------

create or replace view public.failed_deliveries
with (security_invoker = true) as
select d.id, d.org_id, d.kind as channel, d.destination, d.attempts, d.last_error,
       d.response_code, d.queued_at, d.updated_at as failed_at,
       n.kind::text as about, n.subject, n.entity_type, n.entity_id
  from public.message_deliveries d
  join public.notifications n on n.id = d.notification_id
 where d.status = 'FAILED';

revoke all on public.failed_deliveries from anon;
grant select on public.failed_deliveries to authenticated;

/*
 * Definer rights, because nobody signed in may write to message_deliveries
 * (0078): only the outbox does. This is the one change a person may make to
 * it, and only someone who may change Messaging for that venue may make it.
 * Returns whether anything was put back.
 */
create or replace function public.retry_delivery(p_delivery uuid)
returns boolean
language plpgsql security definer
set search_path = ''
as $$
declare n integer;
begin
  update public.message_deliveries
     set status = 'PENDING',
         attempts = 0,
         next_attempt_at = now(),
         claimed_at = null,
         last_error = 'retried by ' || coalesce(auth.jwt() ->> 'email', 'the venue')
                      || ' after: ' || coalesce(last_error, 'no error recorded'),
         updated_at = now()
   where id = p_delivery and status = 'FAILED'
     and public.can_write_section('MESSAGING', org_id, null);
  get diagnostics n = row_count;
  return n > 0;
end $$;

revoke all on function public.retry_delivery(uuid) from public, anon;
grant execute on function public.retry_delivery(uuid) to authenticated;
