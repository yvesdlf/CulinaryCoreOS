-- ---------------------------------------------------------------------------
-- A forgotten clock-out is a short day, not a missing one
-- ---------------------------------------------------------------------------
-- `labour_cost_daily` has carried an `open_punches` column since 0114, "because
-- a day where somebody forgot to clock out is a day whose figure is short and
-- nothing else would say so". It has never said so. The `worked` aggregate
-- filtered `where t.clock_out_at is not null` before counting
-- `count(*) filter (where t.still_open)`, so every open punch was removed
-- before it could be counted: the column was always nought.
--
-- Two things went wrong because of it, and neither was visible:
--
--   A day with a finished shift and a forgotten one read as a clean day. The
--   finished shift's hours were right; nothing said the total was short.
--
--   A day with only a forgotten clock-out had no row at all. The person was
--   at work and the day disappeared — from the payroll report, from the
--   payroll file, and for somebody on a monthly salary, from their cost.
--
-- The payroll file (`build_payroll_run`) sums `open_punches` onto every line,
-- and the payroll panel lists the short lines before a run is sent. Neither
-- had ever had anything to show.
--
-- ── The fix ─────────────────────────────────────────────────────────────────
--
-- The filter goes. Nothing else changes:
--
--   An open punch keeps the hours `time_entries_effective` gives it, which is
--   null — "null, not zero, because somebody still clocked in and a zero would
--   say they worked a shift of no length" (0114). `sum` passes over it, so a
--   mixed day's hours are the finished shifts', and a day with only an open
--   punch has null hours and, on an hourly rate, null cost. That is the honest
--   figure: unknown, and flagged.
--
--   A monthly salary accrues a day's pay for a day with only an open punch,
--   as it does for any other day the person worked. Whether they remembered
--   to clock out does not change what the day costs.
--
-- Every reader was checked for a null escaping into arithmetic: the unit
-- labour view drops rows where both revenue and labour are null and only
-- computes a percentage over a cost that is present; the profit ledger keeps
-- `where amount is not null`; the payroll report and productivity guard every
-- division with `case when coalesce(..., 0) > 0`; the payroll line's hours and
-- gross are nullable columns.
--
-- Replaced rather than dropped, with the columns, their order and their types
-- unchanged: `cascade` on this view takes five others with it.
-- ---------------------------------------------------------------------------

create or replace view labour_cost_daily
with (security_invoker = true) as
  with worked as (
    select
      t.org_id,
      t.employee_id,
      (t.clock_in_at at time zone 'UTC')::date as on_date,
      sum(t.hours) as hours,
      count(*) filter (where t.still_open) as open_punches,
      bool_or(t.corrected) as any_corrected
    from public.time_entries_effective t
    group by t.org_id, t.employee_id, (t.clock_in_at at time zone 'UTC')::date
  )
  select
    w.org_id,
    w.employee_id,
    e.business_unit_id,
    w.on_date,
    round(w.hours, 3) as hours,
    r.basis,
    r.amount as rate,
    case r.basis
      when 'HOURLY' then round(w.hours * r.amount, 2)
      when 'MONTHLY' then round(r.amount / extract(day from
             (date_trunc('month', w.on_date::timestamptz) + interval '1 month -1 day')), 2)
    end as cost,
    w.open_punches,
    w.any_corrected as hours_were_corrected
  from worked w
  join public.employees e on e.id = w.employee_id
  left join lateral public.pay_rate_on(w.employee_id, w.on_date) r(basis, amount) on true
  where public.can_read_section('PAY', w.org_id, e.business_unit_id);

grant select on labour_cost_daily to authenticated;
