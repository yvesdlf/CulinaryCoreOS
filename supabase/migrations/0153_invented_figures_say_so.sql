-- ---------------------------------------------------------------------------
-- Invented figures say so, and can be removed without touching real ones
-- ---------------------------------------------------------------------------
-- P7.4 of docs/IMPLEMENTATION_CHECKLIST.md.
--
-- What already worked: the seeds that invent figures mark them. Sample sales
-- periods and sample takings carry source = 'SAMPLE' (seed_sample_sales,
-- seed_takings), and Menu engineering shows a flask beside a sample period.
-- Every seed refuses a database that is not on this machine.
--
-- What did not:
--   - nothing said a whole venue was a demo. The Demo Kitchen looked like a
--     real kitchen on every screen but one;
--   - removing the invented figures meant running SQL by hand.
--
-- Now:
--   - organizations.is_demo marks a venue whose every figure is invented.
--     Only the seed sets it: nobody signed in can switch it on or off, so a
--     real venue cannot be relabelled as a demo, nor a demo passed off as
--     real;
--   - sample_data_counts(org) says how many invented rows a venue holds;
--   - remove_sample_data(org) deletes those rows and nothing else. It is the
--     owner's to run. It selects on source = 'SAMPLE' and on the venue, and
--     on nothing else, so a figure a person entered or a till file brought in
--     is out of its reach by construction, not by care.
-- ---------------------------------------------------------------------------

alter table public.organizations
  add column if not exists is_demo boolean not null default false;

comment on column public.organizations.is_demo is
  'Every figure in this venue is invented. Set by the seed only; see 0153.';

create or replace function public.organizations_demo_is_the_seeds()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if auth.uid() is not null and new.is_demo is distinct from
       (case when tg_op = 'UPDATE' then old.is_demo else false end) then
    raise exception 'whether a venue is a demo is set when it is seeded, not from the app'
      using errcode = '42501';
  end if;
  return new;
end $$;

drop trigger if exists organizations_demo_is_the_seeds on public.organizations;
create trigger organizations_demo_is_the_seeds
  before insert or update of is_demo on public.organizations
  for each row execute function public.organizations_demo_is_the_seeds();

/*
 * Counts read through the caller's own rights: whoever cannot see a venue's
 * takings sees no count for them either.
 */
create or replace function public.sample_data_counts(p_org uuid)
returns table (kind text, sample_rows bigint)
language sql stable
set search_path = ''
as $$
  select 'sales periods', count(*) from public.sales_periods
   where org_id = p_org and source = 'SAMPLE'
  union all
  select 'daily takings', count(*) from public.daily_takings
   where org_id = p_org and source = 'SAMPLE';
$$;

revoke all on function public.sample_data_counts(uuid) from public, anon;
grant execute on function public.sample_data_counts(uuid) to authenticated;

create or replace function public.remove_sample_data(p_org uuid)
returns table (kind text, removed bigint)
language plpgsql security definer
set search_path = ''
as $$
declare
  n_periods bigint;
  n_takings bigint;
begin
  if not public.auth_is_owner(p_org) then
    raise exception 'only an owner can remove sample data' using errcode = '42501';
  end if;

  delete from public.sales_periods where org_id = p_org and source = 'SAMPLE';
  get diagnostics n_periods = row_count;
  delete from public.daily_takings where org_id = p_org and source = 'SAMPLE';
  get diagnostics n_takings = row_count;

  return query values ('sales periods', n_periods), ('daily takings', n_takings);
end $$;

revoke all on function public.remove_sample_data(uuid) from public, anon;
grant execute on function public.remove_sample_data(uuid) to authenticated;
