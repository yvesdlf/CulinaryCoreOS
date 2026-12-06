-- ---------------------------------------------------------------------------
-- The pace against the forecast: the last seven days and the next seven
-- ---------------------------------------------------------------------------
-- D2 of docs/SIMPHONY_DASHBOARD_PLAN.md. The dashboard says what the money
-- did; this says whether it is running ahead of or behind what was expected,
-- and what is expected next — the forecast 0107 already stores and nobody
-- sees outside the Sales page.
--
-- One row per day from seven before the given day to seven after it:
--
--   actual_net      what was posted (revenue_daily), null when nothing was —
--                   a day nobody posted is not a day that took nothing
--   forecast_net    what sales_forecasts expected, null when none was made
--   outlets_actual  how many outlets posted, and outlets_forecast how many
--                   had a forecast, so a comparison over different outlets
--                   says so rather than reading as a shortfall
--   thin_evidence   any forecast that day rests on fewer than three samples
--                   (forecast_accuracy's own rule)
--   is_future       after the venue's today
--
-- Gates are the tables' own: takings per outlet (REVENUE), forecasts venue-
-- wide (REVENUE). A head of department holding Revenue on one outlet sees that
-- outlet's actuals and no forecast — which outlets_forecast = 0 makes plain.
-- ---------------------------------------------------------------------------

create or replace function public.sales_pace(p_on date)
returns table (
  on_date date,
  actual_net numeric,
  forecast_net numeric,
  outlets_actual integer,
  outlets_forecast integer,
  thin_evidence boolean,
  is_future boolean
)
language plpgsql
stable
set search_path = ''
as $$
declare
  org uuid := public.auth_default_org_id();
  today date := (now() at time zone public.venue_timezone())::date;
begin
  if p_on is null then
    raise exception 'a sales pace needs a day'
      using hint = 'Usually today.';
  end if;

  return query
  with days as (
    select g::date as d
      from generate_series(p_on - 7, p_on + 7, interval '1 day') g
  ),
  act as (
    select r.on_date, sum(r.net_amount) as net,
           count(distinct r.business_unit_id)::integer as n
      from public.revenue_daily r
     where r.org_id = org
       and r.on_date between p_on - 7 and p_on + 7
     group by r.on_date
  ),
  fc as (
    select f.forecast_for, sum(f.net_sales) as net,
           count(distinct f.business_unit_id)::integer as n,
           bool_or(coalesce(f.samples_used, 0) < 3) as thin
      from public.sales_forecasts f
     where f.org_id = org
       and f.forecast_for between p_on - 7 and p_on + 7
     group by f.forecast_for
  )
  select days.d, act.net, fc.net,
         coalesce(act.n, 0), coalesce(fc.n, 0),
         coalesce(fc.thin, false),
         days.d > today
    from days
    left join act on act.on_date = days.d
    left join fc on fc.forecast_for = days.d
   order by days.d;
end $$;

comment on function public.sales_pace(date) is
  'Fifteen days around a date: net posted, net forecast, how many outlets each '
  'covers, whether a forecast rests on thin evidence, and whether the day is '
  'after the venue''s today. Invoker rights over revenue_daily and '
  'sales_forecasts (REVENUE-gated); venue-scoped.';

revoke all on function public.sales_pace(date) from anon;
grant execute on function public.sales_pace(date) to authenticated;
