-- ---------------------------------------------------------------------------
-- A till file is read once, and every row of it is checked first
-- ---------------------------------------------------------------------------
-- P2.1–P2.3 of docs/IMPLEMENTATION_CHECKLIST.md. The contract itself is
-- written out in docs/POS_IMPORT_CONTRACT.md; this is where it is enforced.
--
-- Two things a till gives a venue, and where each lands:
--
--   takings   per business date, outlet and channel: gross, covers, and what
--             a platform kept. Lands in daily_takings, and from there in
--             every revenue report (revenue_daily is a view over it).
--   items     per dish over a period: units and net sales. Lands in
--             sales_periods / sales_lines, the menu-engineering mix, through
--             the import that already exists on that page.
--
-- What this adds:
--
--   daily_takings.source is now one of MANUAL, FILE, POS or SAMPLE. Before,
--   it was free text that only ever held SAMPLE and MANUAL.
--
--   pos_import_batches   one row per file offered, kept whether or not it was
--                        accepted. The content hash is the idempotency key: a
--                        file already applied is refused by name, not
--                        applied twice.
--
--   import_takings(source, filename, rows)
--                        checks every row before writing any: the date (not
--                        after the venue's today), the outlet and channel
--                        codes (this venue's), and the amounts. One bad row
--                        refuses the whole file, and the refusal lists what
--                        is wrong, row by row. A refund is a negative row on
--                        the day it was given; rows for the same date, outlet
--                        and channel are summed, and a day that sums below
--                        nothing is refused.
--
--                        Overlap: a day already imported from a file is
--                        replaced by the newer file (a corrected export). A
--                        day somebody typed by hand is never overwritten by a
--                        file: it is refused, naming the day, so a person
--                        decides.
--
--   sales_periods.content_hash
--                        the same idempotency for the items import: the same
--                        file offered twice is refused.
--
-- A scheduled import of a till's export file is a file import (FILE). Only a
-- live adapter writes POS, and none exists yet (P2.5), so nothing here may be
-- described as real-time.
-- ---------------------------------------------------------------------------

alter table public.daily_takings
  add constraint daily_takings_source_known
  check (source in ('MANUAL', 'FILE', 'POS', 'SAMPLE'));

alter table public.sales_periods add column if not exists content_hash text;
create unique index if not exists sales_periods_file_once
  on public.sales_periods (org_id, content_hash) where content_hash is not null;

create table public.pos_import_batches (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.organizations(id) on delete cascade,
  kind text not null default 'TAKINGS' check (kind in ('TAKINGS')),
  source text not null check (source in ('FILE', 'POS')),
  filename text,
  content_hash text not null,
  rows_in integer not null default 0,
  days_written integer not null default 0,
  from_date date,
  to_date date,
  status text not null check (status in ('APPLIED', 'REFUSED')),
  refusal text,
  created_at timestamptz not null default now(),
  created_by_email text default (auth.jwt() ->> 'email')
);

create unique index pos_import_batches_applied_once
  on public.pos_import_batches (org_id, kind, content_hash) where status = 'APPLIED';

alter table public.pos_import_batches enable row level security;
create policy pos_import_batches_read on public.pos_import_batches for select to authenticated
  using (public.can_read_section('REVENUE', org_id));
-- Written only through import_takings, which runs with the caller's rights:
-- whoever may write takings may record that they tried.
create policy pos_import_batches_insert on public.pos_import_batches for insert to authenticated
  with check (public.can_write_section('REVENUE', org_id));
revoke all on public.pos_import_batches from anon;
grant select, insert on public.pos_import_batches to authenticated;
delete from public.section_read_rules where table_name = 'pos_import_batches';
insert into public.section_read_rules (table_name, section_code) values ('pos_import_batches', 'REVENUE');


create or replace function public.import_takings(p_source text, p_filename text, p_rows jsonb)
returns table (batch_id uuid, status text, days_written integer, refusal text)
language plpgsql
volatile
set search_path = ''
as $$
#variable_conflict use_column
declare
  org uuid := public.auth_default_org_id();
  today date := (now() at time zone public.venue_timezone())::date;
  h text;
  problems text[] := '{}';
  r record;
  n integer := 0;
  bid uuid;
  prior timestamptz;
  clash text;
begin
  if p_source not in ('FILE', 'POS') then
    raise exception 'an import is from a FILE or the POS';
  end if;
  if p_rows is null or jsonb_typeof(p_rows) <> 'array' or jsonb_array_length(p_rows) = 0 then
    raise exception 'an import needs rows';
  end if;
  if jsonb_array_length(p_rows) > 5000 then
    raise exception 'an import takes at most 5000 rows; split the file';
  end if;

  -- The same rows, in the same order, are the same file.
  h := encode(extensions.digest(p_rows::text, 'sha256'), 'hex');

  select b.created_at into prior from public.pos_import_batches b
   where b.org_id = org and b.kind = 'TAKINGS' and b.content_hash = h and b.status = 'APPLIED';
  if prior is not null then
    raise exception 'this file was already imported on %', to_char(prior, 'YYYY-MM-DD HH24:MI')
      using hint = 'Nothing was changed.';
  end if;

  -- Every row checked before any is written.
  for r in
    select x.ord, x.v,
           x.v ->> 'date' as d, x.v ->> 'outlet' as outlet, x.v ->> 'channel' as channel,
           x.v ->> 'gross' as gross, x.v ->> 'covers' as covers, x.v ->> 'commission' as commission
      from jsonb_array_elements(p_rows) with ordinality as x(v, ord)
  loop
    begin
      if r.d is null or r.d !~ '^\d{4}-\d{2}-\d{2}$' or r.d::date::text <> r.d then
        raise exception 'bad date';
      end if;
      if r.d::date > today then
        problems := problems || format('row %s: %s is after today', r.ord, r.d);
      end if;
    exception when others then
      -- An impossible day (the 31st of April) is a bad date, not an error.
      problems := problems || format('row %s: "%s" is not a date (YYYY-MM-DD)', r.ord, coalesce(r.d, ''));
    end;
    if not exists (select 1 from public.business_units u where u.org_id = org and u.code = r.outlet) then
      problems := problems || format('row %s: no outlet with code "%s"', r.ord, coalesce(r.outlet, ''));
    end if;
    if not exists (select 1 from public.revenue_channels c where c.org_id = org and c.code = r.channel) then
      problems := problems || format('row %s: no channel with code "%s"', r.ord, coalesce(r.channel, ''));
    end if;
    if r.gross is null or r.gross !~ '^-?\d+(\.\d+)?$' then
      problems := problems || format('row %s: gross "%s" is not a number', r.ord, coalesce(r.gross, ''));
    end if;
    if r.covers is not null and r.covers !~ '^\d+$' then
      problems := problems || format('row %s: covers "%s" is not a whole number', r.ord, r.covers);
    end if;
    if r.commission is not null and r.commission !~ '^\d+(\.\d+)?$' then
      problems := problems || format('row %s: commission "%s" is not a number', r.ord, r.commission);
    end if;
  end loop;

  if cardinality(problems) = 0 then
    -- Summed per day, outlet and channel: refunds are negative rows.
    for r in
      select v ->> 'date' as d, v ->> 'outlet' as outlet, v ->> 'channel' as channel,
             sum((v ->> 'gross')::numeric) as gross
        from jsonb_array_elements(p_rows) v
       group by 1, 2, 3
      having sum((v ->> 'gross')::numeric) < 0
          or sum(coalesce((v ->> 'commission')::numeric, 0)) > sum((v ->> 'gross')::numeric)
    loop
      problems := problems || format('%s %s %s: %s', r.d, r.outlet, r.channel,
        case when r.gross < 0 then 'refunds exceed sales (' || r.gross || ')'
             else 'commission is more than the takings' end);
    end loop;

    -- A day typed by hand is not overwritten by a file.
    select string_agg(format('%s %s %s', t.on_date, u.code, c.code), ', ' order by t.on_date)
      into clash
      from public.daily_takings t
      join public.business_units u on u.id = t.business_unit_id
      join public.revenue_channels c on c.id = t.channel_id
     where t.org_id = org and t.source = 'MANUAL'
       and (t.on_date::text, u.code, c.code) in (
         select v ->> 'date', v ->> 'outlet', v ->> 'channel' from jsonb_array_elements(p_rows) v);
    if clash is not null then
      problems := problems || ('typed by hand already, not overwritten: ' || clash);
    end if;
  end if;

  if cardinality(problems) > 0 then
    insert into public.pos_import_batches (org_id, source, filename, content_hash, rows_in, status, refusal)
    values (org, p_source, p_filename, h, jsonb_array_length(p_rows), 'REFUSED',
            array_to_string(problems[1:20], '; ')
              || case when cardinality(problems) > 20
                      then format('; and %s more', cardinality(problems) - 20) else '' end)
    returning id into bid;
    return query select bid, 'REFUSED'::text, 0, (select b.refusal from public.pos_import_batches b where b.id = bid);
    return;
  end if;

  insert into public.daily_takings
    (org_id, business_unit_id, channel_id, on_date, gross_amount, covers, commission_amount,
     source, recorded_by_email, note)
  select org, u.id, c.id, (v ->> 'date')::date,
         sum((v ->> 'gross')::numeric),
         nullif(sum(coalesce((v ->> 'covers')::integer, 0)), 0),
         nullif(sum(coalesce((v ->> 'commission')::numeric, 0)), 0),
         p_source, auth.jwt() ->> 'email', 'imported: ' || coalesce(p_filename, 'file')
    from jsonb_array_elements(p_rows) v
    join public.business_units u on u.org_id = org and u.code = v ->> 'outlet'
    join public.revenue_channels c on c.org_id = org and c.code = v ->> 'channel'
   group by u.id, c.id, (v ->> 'date')::date
  on conflict (business_unit_id, channel_id, on_date) do update
     set gross_amount = excluded.gross_amount,
         covers = excluded.covers,
         commission_amount = excluded.commission_amount,
         source = excluded.source,
         note = excluded.note,
         updated_at = now()
   where public.daily_takings.source in ('FILE', 'POS', 'SAMPLE');
  get diagnostics n = row_count;

  insert into public.pos_import_batches
    (org_id, source, filename, content_hash, rows_in, days_written, from_date, to_date, status)
  select org, p_source, p_filename, h, jsonb_array_length(p_rows), n,
         min((v ->> 'date')::date), max((v ->> 'date')::date), 'APPLIED'
    from jsonb_array_elements(p_rows) v
  returning id into bid;

  return query select bid, 'APPLIED'::text, n, null::text;
end $$;

comment on function public.import_takings(text, text, jsonb) is
  'Import till takings per docs/POS_IMPORT_CONTRACT.md: every row checked '
  'first, one bad row refuses the file with reasons, the same file twice is '
  'refused, a file never overwrites a day typed by hand. Invoker rights: '
  'daily_takings'' own REVENUE gate decides who may write.';

revoke all on function public.import_takings(text, text, jsonb) from anon;
grant execute on function public.import_takings(text, text, jsonb) to authenticated;
