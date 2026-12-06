-- ---------------------------------------------------------------------------
-- Which days make money, how a day compares, and which days were never posted
-- ---------------------------------------------------------------------------
-- Three of the reports the Simphony research (docs/research/simphony-vs-ccos.md)
-- found the venue already relies on there and CCOS did not have. All three read
-- `revenue_daily`, so each inherits its REVENUE gate per outlet, and each is
-- scoped to the venue the reader is in (`auth_default_org_id()`) — row-level
-- security says "may I see this", not "is this mine".
--
--   sales_variance(day)   A business date against the same weekday a week
--                         before and the same weekday 52 weeks before, per
--                         outlet. 364 days, not "a year": a Saturday is
--                         compared with a Saturday, which is the comparison a
--                         venue means when it asks how today did.
--
--   sales_by_weekday      Takings and covers by day of the week over a range,
--                         averaged over the days that actually traded. Always
--                         seven rows: a weekday that never traded is a row of
--                         noughts with its calendar count, not a missing line.
--
--   posting_calendar      Every date in a range, and whether its takings were
--                         posted: by every outlet that posts in that range, by
--                         some of them, or by none. A date after the venue's
--                         today is FUTURE, not MISSING. The data-health view
--                         the honest-caveats reports point at.
-- ---------------------------------------------------------------------------

create or replace function public.sales_variance(p_on date)
returns table (
  business_unit_code text,
  business_unit_name text,
  net numeric,
  covers integer,
  net_week_before numeric,
  covers_week_before integer,
  net_year_before numeric,
  covers_year_before integer,
  vs_week_percent numeric,
  vs_year_percent numeric
)
language plpgsql
stable
set search_path = ''
as $$
declare
  org uuid := public.auth_default_org_id();
begin
  if p_on is null then
    raise exception 'a sales variance needs a date'
      using hint = 'Pick the business date to compare.';
  end if;

  return query
  with d as (
    select r.business_unit_code as code, r.business_unit_name as uname,
           sum(r.net_amount) filter (where r.on_date = p_on)       as n0,
           sum(r.covers)     filter (where r.on_date = p_on)       as c0,
           sum(r.net_amount) filter (where r.on_date = p_on - 7)   as n1,
           sum(r.covers)     filter (where r.on_date = p_on - 7)   as c1,
           sum(r.net_amount) filter (where r.on_date = p_on - 364) as n2,
           sum(r.covers)     filter (where r.on_date = p_on - 364) as c2
      from public.revenue_daily r
     where r.org_id = org
       and r.on_date in (p_on, p_on - 7, p_on - 364)
     group by r.business_unit_code, r.business_unit_name
  )
  select d.code, d.uname,
         d.n0, d.c0::integer, d.n1, d.c1::integer, d.n2, d.c2::integer,
         -- Against nothing there is no percentage, not an infinite one.
         case when coalesce(d.n1, 0) <> 0
              then round((coalesce(d.n0, 0) - d.n1) / d.n1 * 100, 1) end,
         case when coalesce(d.n2, 0) <> 0
              then round((coalesce(d.n0, 0) - d.n2) / d.n2 * 100, 1) end
    from d
   order by d.n0 desc nulls last, d.code;
end $$;

comment on function public.sales_variance(date) is
  'Net sales and covers per outlet on one business date, against the same '
  'weekday 7 days and 364 days before, with variance percentages. Invoker '
  'rights over revenue_daily (REVENUE-gated per outlet); venue-scoped.';

revoke all on function public.sales_variance(date) from anon;
grant execute on function public.sales_variance(date) to authenticated;


create or replace function public.sales_by_weekday(p_from date, p_to date)
returns table (
  weekday integer,
  weekday_name text,
  calendar_days integer,
  trading_days integer,
  net numeric,
  covers integer,
  avg_net_per_trading_day numeric,
  avg_spend numeric,
  share_of_net numeric
)
language plpgsql
stable
set search_path = ''
as $$
declare
  org uuid := public.auth_default_org_id();
begin
  if p_from is null or p_to is null then
    raise exception 'a weekday report needs a period'
      using hint = 'Both dates are required.';
  end if;
  if p_to < p_from then
    raise exception 'the period ends before it begins';
  end if;
  if p_to - p_from > 731 then
    raise exception 'a weekday report covers at most two years';
  end if;

  return query
  with days as (
    select g::date as on_date, extract(isodow from g)::integer as dow
      from generate_series(p_from, p_to, interval '1 day') g
  ),
  daily as (
    select r.on_date, sum(r.net_amount) as net, sum(r.covers) as covers
      from public.revenue_daily r
     where r.org_id = org
       and r.on_date between p_from and p_to
     group by r.on_date
  ),
  total as (select sum(daily.net) as all_net from daily),
  w as (
    select dd.dow,
           count(*)::integer as cal,
           count(dl.on_date)::integer as traded,
           coalesce(sum(dl.net), 0) as net,
           coalesce(sum(dl.covers), 0)::integer as covers
      from days dd
      left join daily dl on dl.on_date = dd.on_date
     group by dd.dow
  )
  select s.dow,
         (array['Monday','Tuesday','Wednesday','Thursday','Friday',
                'Saturday','Sunday'])[s.dow],
         coalesce(w.cal, 0),
         coalesce(w.traded, 0),
         coalesce(w.net, 0),
         coalesce(w.covers, 0),
         -- Averaged over the days that traded: a closed Monday is not a
         -- Monday that took nothing.
         case when coalesce(w.traded, 0) > 0 then round(w.net / w.traded, 2) end,
         case when coalesce(w.covers, 0) > 0 then round(w.net / w.covers, 2) end,
         case when coalesce((select all_net from total), 0) > 0
              then round(coalesce(w.net, 0) / (select all_net from total) * 100, 1) end
    from generate_series(1, 7) s(dow)
    left join w on w.dow = s.dow
   order by s.dow;
end $$;

comment on function public.sales_by_weekday(date, date) is
  'Venue takings and covers by ISO weekday over a range: calendar days, days '
  'that traded, net, covers, average net per trading day, weighted average '
  'spend and share of net. Always seven rows. Invoker rights over '
  'revenue_daily (REVENUE-gated per outlet); venue-scoped.';

revoke all on function public.sales_by_weekday(date, date) from anon;
grant execute on function public.sales_by_weekday(date, date) to authenticated;


create or replace function public.posting_calendar(p_from date, p_to date)
returns table (
  on_date date,
  outlets_posted integer,
  outlets_expected integer,
  net numeric,
  status text
)
language plpgsql
stable
set search_path = ''
as $$
declare
  org uuid := public.auth_default_org_id();
  today date := (now() at time zone public.venue_timezone())::date;
begin
  if p_from is null or p_to is null then
    raise exception 'a posting calendar needs a period'
      using hint = 'Both dates are required.';
  end if;
  if p_to < p_from then
    raise exception 'the period ends before it begins';
  end if;
  if p_to - p_from > 400 then
    raise exception 'a posting calendar covers at most 400 days';
  end if;

  return query
  with posted as (
    select r.on_date, r.business_unit_id, sum(r.net_amount) as net
      from public.revenue_daily r
     where r.org_id = org
       and r.on_date between p_from and p_to
     group by r.on_date, r.business_unit_id
  ),
  -- The outlets that post in this range are the ones a date is measured
  -- against. One that never posted in it is not expected to; one the reader
  -- may not see is not counted at all, so nothing here leaks its existence.
  expected as (select count(distinct business_unit_id)::integer as n from posted),
  per_day as (
    select p.on_date, count(*)::integer as n, sum(p.net) as net
      from posted p group by p.on_date
  )
  select g::date,
         coalesce(pd.n, 0),
         (select n from expected),
         pd.net,
         case
           when g::date > today then 'FUTURE'
           when (select n from expected) = 0 then 'NO_OUTLETS'
           when coalesce(pd.n, 0) = 0 then 'MISSING'
           when pd.n < (select n from expected) then 'PARTIAL'
           else 'POSTED'
         end
    from generate_series(p_from, p_to, interval '1 day') g
    left join per_day pd on pd.on_date = g::date
   order by g;
end $$;

comment on function public.posting_calendar(date, date) is
  'Every date in a range with how many outlets posted takings against how many '
  'post in that range, the net posted, and a status: POSTED, PARTIAL, MISSING, '
  'FUTURE (after the venue''s today) or NO_OUTLETS. Invoker rights over '
  'revenue_daily (REVENUE-gated per outlet); venue-scoped.';

revoke all on function public.posting_calendar(date, date) from anon;
grant execute on function public.posting_calendar(date, date) to authenticated;
