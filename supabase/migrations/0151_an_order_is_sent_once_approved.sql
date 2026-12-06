-- ---------------------------------------------------------------------------
-- An order goes to the supplier only once it is approved, and only once
-- ---------------------------------------------------------------------------
-- P6.2 of docs/IMPLEMENTATION_CHECKLIST.md.
--
-- What already worked: an order set to ORDERED raises ORDER_SENT for its
-- supplier (0027). That queues one delivery per enabled channel through the
-- outbox, which claims before sending, retries five times with backoff and
-- keeps the provider's id (0031, 0033, 0069, 0070). With no channel, or no
-- number for the supplier, the delivery is SKIPPED, not attempted. The
-- supplier confirms in the vendor portal (acknowledged_at).
--
-- What did not: nothing on purchase_orders asked whether the order was
-- approved. The Purchasing screen went from DRAFT to "Mark ordered" in one
-- click, and the approval tiers for purchase orders (approval_policies,
-- PURCHASE_ORDER) were never consulted.
--
-- Now an order reaches ORDERED only if one of these holds:
--   - an APPROVED approval event for the order itself, which 0085 already
--     checks against the tiers and segregation of duties; or
--   - it was raised from a requisition that was approved, and the order is
--     for no more than that requisition's total. The requisition's approval
--     is the decision to spend that money.
-- A write with no signed-in caller (seeds, imports run by the service) is
-- not held to this, as elsewhere.
--
-- Once ORDERED, setting ORDERED again changes nothing and sends nothing: the
-- notification fires on the change of status only.
-- ---------------------------------------------------------------------------

create or replace function public.order_is_approved(p_order uuid)
returns boolean
language sql stable
set search_path = ''
as $$
  select exists (
           select 1 from public.approval_events e
            where e.document_type = 'PURCHASE_ORDER' and e.document_id = p_order
              and e.action = 'APPROVED')
      or exists (
           select 1 from public.purchase_orders p
             join public.requisitions r on r.id = p.requisition_id
            where p.id = p_order
              and r.status in ('APPROVED', 'ORDERED', 'PARTIALLY_RECEIVED', 'RECEIVED', 'CLOSED')
              and coalesce(p.total_amount, 0) <= coalesce(r.total_amount, 0));
$$;

revoke all on function public.order_is_approved(uuid) from public, anon;
grant execute on function public.order_is_approved(uuid) to authenticated;

create or replace function public.enforce_order_approval()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if auth.uid() is null or new.status <> 'ORDERED' then
    return new;
  end if;
  if tg_op = 'UPDATE' and old.status = 'ORDERED' then
    return new;
  end if;
  if tg_op = 'INSERT' then
    raise exception 'an order is raised as a draft and approved before it is sent';
  end if;
  if not public.order_is_approved(new.id) then
    raise exception 'order % is not approved: it cannot be sent to the supplier', new.reference
      using hint = 'Approve the order, or raise it from an approved requisition for no more than its total.';
  end if;
  return new;
end $$;

drop trigger if exists purchase_orders_approved_to_send on public.purchase_orders;
create trigger purchase_orders_approved_to_send
  before insert or update of status on public.purchase_orders
  for each row execute function public.enforce_order_approval();

/*
 * What happened to an order's message, for the screen that sent it: one row
 * per channel, from the outbox.
 *
 * Definer rights, because a message addressed to a supplier is readable by
 * that supplier only, and the buyer still needs to know whether their order
 * left. Whoever may read the order may read where it went, and nothing else:
 * no message text, no other order.
 */
create or replace function public.order_send_evidence(p_order uuid)
returns table (channel text, destination text, status text, attempts integer,
               last_error text, sent_at timestamptz, external_id text, queued_at timestamptz)
language sql stable security definer
set search_path = ''
as $$
  select d.kind, d.destination, d.status, d.attempts, d.last_error, d.sent_at, d.external_id, d.queued_at
    from public.purchase_orders p
    join public.notifications n
      on n.entity_type = 'purchase_order' and n.entity_id = p.id and n.kind = 'ORDER_SENT'
    join public.message_deliveries d on d.notification_id = n.id
   where p.id = p_order
     and public.can_read_section('PURCHASING', p.org_id, p.business_unit_id)
   order by d.queued_at;
$$;

revoke all on function public.order_send_evidence(uuid) from public, anon;
grant execute on function public.order_send_evidence(uuid) to authenticated;

/*
 * Found while testing this: an approval recorded by the screen carries no
 * org_id (recordApproval sends none), and triggers run in name order, so
 * approval_events_enforce ran before approval_events_set_org filled it in.
 * The rules then found the approver a member of no organisation and refused
 * every approval made from the app. The tests always passed org_id, so they
 * never saw it. The venue is now taken from the document itself, first.
 */
create or replace function public.approval_event_org()
returns trigger
language plpgsql security definer
set search_path = ''
as $$
begin
  if new.org_id is null then
    new.org_id := case new.document_type
      when 'REQUISITION' then (select r.org_id from public.requisitions r where r.id = new.document_id)
      when 'PURCHASE_ORDER' then (select p.org_id from public.purchase_orders p where p.id = new.document_id)
    end;
  end if;
  return new;
end $$;

drop trigger if exists approval_events_a_org on public.approval_events;
create trigger approval_events_a_org
  before insert on public.approval_events
  for each row execute function public.approval_event_org();
