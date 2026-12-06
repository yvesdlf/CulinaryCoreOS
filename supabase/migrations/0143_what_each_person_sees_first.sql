-- ---------------------------------------------------------------------------
-- What each person sees first: dashboard layouts and "My reports"
-- ---------------------------------------------------------------------------
-- D3 and L1 of docs/SIMPHONY_DASHBOARD_PLAN.md, built together because they
-- are the same shape: a venue sets a default per role, a person may override
-- it, and the screen shows the first of those that exists.
--
--   surface DASHBOARD  the tiles on the dashboard, in order. A tile left out
--                      is hidden; an empty list hides them all.
--   surface REPORTS    "My reports": the reports pinned above the library,
--                      in order — a role's curation or a person's favourites.
--
-- A layout is a preference, never a permission. The tiles and reports read
-- views and functions that keep their own gates, so a layout naming a report
-- the reader may not see shows them nothing more than leaving it out would;
-- the screen also drops it, but that is tidiness, not the control.
--
-- Item keys are the app's own registry keys (`money`, `pace`, `labour` …).
-- They are checked for shape and count here, not against the registry: a
-- key the app no longer knows is skipped by the app, so retiring a report
-- never strands anybody's layout.
--
-- Who may write what:
--   a person's own row         that person
--   a role's default           whoever may write the ADMIN section
-- and everybody in the venue may read its role defaults (what the screen
-- falls back to) and their own row — not another person's.
-- ---------------------------------------------------------------------------

create table public.screen_layouts (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.organizations(id) on delete cascade,
  surface text not null check (surface in ('DASHBOARD', 'REPORTS')),
  -- Exactly one of the two: a role's default or one person's own.
  role public.org_role,
  user_id uuid references auth.users(id) on delete cascade,
  items text[] not null default '{}',
  updated_at timestamptz not null default now(),
  updated_by uuid default auth.uid(),
  constraint screen_layouts_one_owner check ((role is null) <> (user_id is null)),
  constraint screen_layouts_items_shape check (
    cardinality(items) <= 60
    and array_to_string(items, ',') ~ '^([a-z][a-z0-9-]{0,39}(,[a-z][a-z0-9-]{0,39})*)?$'
  )
);

create unique index screen_layouts_role_once
  on public.screen_layouts (org_id, surface, role) where role is not null;
create unique index screen_layouts_person_once
  on public.screen_layouts (org_id, surface, user_id) where user_id is not null;

comment on table public.screen_layouts is
  'Ordered tile keys (DASHBOARD) or pinned report keys (REPORTS) for a role '
  'default or one person. A preference, not a permission: what each tile or '
  'report shows stays gated by its own view.';

alter table public.screen_layouts enable row level security;

create policy screen_layouts_read on public.screen_layouts
  for select to authenticated
  using (
    org_id in (select public.auth_org_ids())
    and (role is not null or user_id = (select auth.uid()))
  );

create policy screen_layouts_insert on public.screen_layouts
  for insert to authenticated
  with check (
    org_id in (select public.auth_org_ids())
    and (
      (user_id = (select auth.uid()) and role is null)
      or (role is not null and public.can_write_section('ADMIN', org_id))
    )
  );

create policy screen_layouts_update on public.screen_layouts
  for update to authenticated
  using (
    org_id in (select public.auth_org_ids())
    and (user_id = (select auth.uid())
         or (role is not null and public.can_write_section('ADMIN', org_id)))
  )
  with check (
    org_id in (select public.auth_org_ids())
    and (
      (user_id = (select auth.uid()) and role is null)
      or (role is not null and public.can_write_section('ADMIN', org_id))
    )
  );

create policy screen_layouts_delete on public.screen_layouts
  for delete to authenticated
  using (
    org_id in (select public.auth_org_ids())
    and (user_id = (select auth.uid())
         or (role is not null and public.can_write_section('ADMIN', org_id)))
  );

revoke all on public.screen_layouts from anon;
grant select, insert, update, delete on public.screen_layouts to authenticated;


-- The layout a screen should show: the caller's own, else their role's
-- default in the venue they are in, else none (and the app's built-in
-- order). `source` says which, so the screen can say "your layout" or
-- "the Chef default" and offer to reset.
create or replace function public.my_screen_layout(p_surface text)
returns table (items text[], source text)
language plpgsql
stable
set search_path = ''
as $$
declare
  org uuid := public.auth_default_org_id();
  me uuid := auth.uid();
  my_role public.org_role;
begin
  if p_surface is null or p_surface not in ('DASHBOARD', 'REPORTS') then
    raise exception 'a layout is for DASHBOARD or REPORTS';
  end if;

  select m.role into my_role
    from public.organization_members m
   where m.organization_id = org and m.user_id = me;

  return query
  select l.items, case when l.user_id is not null then 'PERSON' else 'ROLE' end
    from public.screen_layouts l
   where l.org_id = org
     and l.surface = p_surface
     and (l.user_id = me or (l.role = my_role and my_role is not null))
   order by (l.user_id is not null) desc
   limit 1;
end $$;

comment on function public.my_screen_layout(text) is
  'The caller''s own layout for a surface, else their role''s default in the '
  'current venue, else no row. Invoker rights over screen_layouts.';

revoke all on function public.my_screen_layout(text) from anon;
grant execute on function public.my_screen_layout(text) to authenticated;


-- Save the caller's own layout (an upsert the client cannot get wrong).
create or replace function public.save_my_screen_layout(p_surface text, p_items text[])
returns void
language plpgsql
volatile
set search_path = ''
as $$
declare
  org uuid := public.auth_default_org_id();
begin
  insert into public.screen_layouts (org_id, surface, user_id, items)
  values (org, p_surface, auth.uid(), coalesce(p_items, '{}'))
  on conflict (org_id, surface, user_id) where user_id is not null
  do update set items = excluded.items, updated_at = now(), updated_by = auth.uid();
end $$;

revoke all on function public.save_my_screen_layout(text, text[]) from anon;
grant execute on function public.save_my_screen_layout(text, text[]) to authenticated;


-- Save a role's default. Invoker rights: the insert/update policies decide,
-- so somebody without ADMIN write is refused by the table, not by this.
create or replace function public.save_role_screen_layout(
  p_surface text, p_role public.org_role, p_items text[])
returns void
language plpgsql
volatile
set search_path = ''
as $$
declare
  org uuid := public.auth_default_org_id();
begin
  if p_role is null then
    raise exception 'a role default needs a role';
  end if;
  insert into public.screen_layouts (org_id, surface, role, items)
  values (org, p_surface, p_role, coalesce(p_items, '{}'))
  on conflict (org_id, surface, role) where role is not null
  do update set items = excluded.items, updated_at = now(), updated_by = auth.uid();
end $$;

revoke all on function public.save_role_screen_layout(text, public.org_role, text[]) from anon;
grant execute on function public.save_role_screen_layout(text, public.org_role, text[]) to authenticated;
