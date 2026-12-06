-- ---------------------------------------------------------------------------
-- What is owed, aged by the venue's calendar rather than the server's
-- ---------------------------------------------------------------------------
-- P1.2 of docs/IMPLEMENTATION_CHECKLIST.md. `ap_aging` (0098) already ages
-- every unpaid supplier invoice into the buckets finance uses. It measured
-- "today" with `current_date`, which is the database server's day in UTC: for
-- a venue east of Greenwich, an invoice due today read as a day overdue from
-- midnight UTC until the venue's own midnight, and moved bucket a day early
-- at every edge. The rest of the reporting (0141, 0142) already uses the
-- venue's day; this brings the ageing into line.
--
-- Same columns, same gate (security invoker over supplier_invoices, so the
-- invoice table's own row-level security decides who sees what), same
-- buckets. `ap_by_supplier` reads this view and needs no change.
-- ---------------------------------------------------------------------------

create or replace view ap_aging
with (security_invoker = true) as
  with today as (select (now() at time zone public.venue_timezone())::date as d)
  select
    i.org_id,
    i.id                as invoice_id,
    i.invoice_number,
    i.supplier_id,
    s.name              as supplier_name,
    i.invoice_date,
    i.due_date,
    i.total_amount,
    i.currency,
    i.status,
    ((select d from today) - i.due_date) as days_overdue,
    case
      when i.due_date is null                        then 'no due date'
      when i.due_date >= (select d from today)        then 'not yet due'
      when (select d from today) - i.due_date <= 30   then '1 to 30'
      when (select d from today) - i.due_date <= 60   then '31 to 60'
      when (select d from today) - i.due_date <= 90   then '61 to 90'
      else 'over 90'
    end                 as bucket
  from public.supplier_invoices i
  left join public.suppliers s on s.id = i.supplier_id
  where i.status in ('APPROVED_FOR_PAYMENT', 'MATCHING', 'DISPUTED', 'EXCEPTION');

revoke all on ap_aging, ap_by_supplier from anon;
grant select on ap_aging, ap_by_supplier to authenticated;

comment on view ap_aging is
  'Every unpaid supplier invoice with days overdue and an ageing bucket, '
  'measured against the venue''s today (venue_timezone). Security invoker over '
  'supplier_invoices.';
