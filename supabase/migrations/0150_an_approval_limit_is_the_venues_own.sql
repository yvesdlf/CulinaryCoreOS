-- ---------------------------------------------------------------------------
-- An approval limit is a placeholder until the venue sets it
-- ---------------------------------------------------------------------------
-- P6.1 of docs/IMPLEMENTATION_CHECKLIST.md. Every venue is seeded with the
-- same three tiers (0 → chef, 5,000,000 → admin, 25,000,000 → owner). They
-- were enforced from the first day, and nothing said that nobody at the venue
-- had ever chosen them.
--
-- Now each tier knows whether the venue set it:
--   confirmed_at / confirmed_by_email   stamped whenever a signed-in person
--                                       adds or changes a tier, and by
--                                       confirm_approval_policies() when the
--                                       venue keeps the starting values as
--                                       they are. A seed (no signed-in caller)
--                                       leaves them empty: a placeholder.
--
-- The tiers are still enforced while they are placeholders: removing the
-- approval step until somebody sets a number would be worse than a number
-- nobody chose. The screens say which it is.
-- ---------------------------------------------------------------------------

alter table public.approval_policies
  add column if not exists confirmed_at timestamptz,
  add column if not exists confirmed_by_email text;

create or replace function public.stamp_approval_policy()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if auth.uid() is null then
    return new;   -- a seed or a migration: a placeholder, not a decision
  end if;
  if tg_op = 'INSERT'
     or new.min_amount is distinct from old.min_amount
     or new.required_role is distinct from old.required_role
     or (new.confirmed_at is distinct from old.confirmed_at and new.confirmed_at is not null) then
    new.confirmed_at := now();
    new.confirmed_by_email := auth.jwt() ->> 'email';
  else
    -- Nobody can clear or back-date a confirmation by hand.
    new.confirmed_at := old.confirmed_at;
    new.confirmed_by_email := old.confirmed_by_email;
  end if;
  return new;
end $$;

drop trigger if exists approval_policies_stamp on public.approval_policies;
create trigger approval_policies_stamp
  before insert or update on public.approval_policies
  for each row execute function public.stamp_approval_policy();

/*
 * "These values are ours": confirm every tier as it stands. Invoker rights,
 * so the Parameters section's own guard decides who may.
 */
create or replace function public.confirm_approval_policies()
returns integer
language plpgsql
set search_path = ''
as $$
declare n integer;
begin
  update public.approval_policies
     set confirmed_at = now()
   where org_id = public.auth_default_org_id() and confirmed_at is null;
  get diagnostics n = row_count;
  return n;
end $$;

revoke all on function public.confirm_approval_policies() from public, anon;
grant execute on function public.confirm_approval_policies() to authenticated;
