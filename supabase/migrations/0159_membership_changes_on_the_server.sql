-- ---------------------------------------------------------------------------
-- Membership changes on the server
-- ---------------------------------------------------------------------------
-- docs/PERMISSIONS_COST_PAYROLL_DESIGN.md, §2.
--
-- The client wrote organization_members and organization_invitations
-- itself: an insert to invite, an update to change a role, a delete to
-- remove somebody. Triggers (0024, 0081) already refused what was not
-- allowed, but a table any member may write is a table one forgotten rule
-- away from letting them.
--
-- Now every change goes through a function:
--   invite_member(org, email, role)   returns the invitation id
--   revoke_invitation(id)
--   set_member_role(org, user, role)  and resets their access to the role's defaults
--   remove_member(org, user)
--   accept_invitation(id)             unchanged (0081)
-- and `authenticated` keeps SELECT only on both tables. The triggers stay:
-- they are the rules, and the functions run them.
--
-- A changed role resets that person's access grid to the new role's
-- defaults. Before, a chef made a viewer kept every grant a chef has,
-- costs included, which is the opposite of what demoting somebody means.
-- The owner can adjust the grid afterwards, as for anybody.
-- ---------------------------------------------------------------------------

-- The defaults for one member, shared by the insert trigger and a role change.
create or replace function public.apply_role_defaults(p_org uuid, p_user uuid, p_role public.org_role)
returns void
language plpgsql security definer
set search_path = ''
as $$
declare
  s record;
  lvl public.access_level;
begin
  if p_role = 'OWNER' then
    return;
  end if;

  perform set_config('ccos.seeding_access_for', p_user::text, true);

  for s in select code from public.app_sections loop
    lvl := case
      when s.code in ('PAY', 'PAY_APPROVE') then 'NONE'::public.access_level
      when p_role = 'ADMIN' then 'WRITE'::public.access_level
      when p_role = 'CHEF' then
        case
          when s.code = 'ADMIN' then 'NONE'::public.access_level
          when s.code = 'PARAMETERS' then 'READ'::public.access_level
          else 'WRITE'::public.access_level
        end
      else
        case
          when s.code in ('ADMIN', 'HR_CASES', 'COSTS', 'SUPPLIER_PRICES', 'PURCHASING')
            then 'NONE'::public.access_level
          else 'READ'::public.access_level
        end
    end;

    if lvl <> 'NONE' then
      insert into public.member_access (org_id, user_id, section_code, level)
      values (p_org, p_user, s.code, lvl)
      on conflict (org_id, user_id, section_code) where business_unit_id is null
        do nothing;
    end if;
  end loop;
end $$;

revoke all on function public.apply_role_defaults(uuid, uuid, public.org_role) from public, anon, authenticated;

create or replace function public.seed_member_access()
returns trigger
language plpgsql security definer
set search_path = ''
as $$
begin
  perform public.apply_role_defaults(new.organization_id, new.user_id, new.role);
  return new;
end $$;

revoke execute on function public.seed_member_access() from authenticated;

create or replace function public.invite_member(p_org uuid, p_email text, p_role public.org_role)
returns uuid
language plpgsql security definer
set search_path = ''
as $$
declare
  addr text := lower(btrim(coalesce(p_email, '')));
  id uuid;
begin
  if not public.auth_is_admin(p_org) then
    raise exception 'only owners and administrators can invite' using errcode = '42501';
  end if;
  if p_role = 'OWNER' and not public.auth_is_owner(p_org) then
    raise exception 'only an owner can invite an owner' using errcode = '42501';
  end if;
  if addr !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then
    raise exception 'that is not an email address';
  end if;
  if exists (select 1 from public.organization_members m
               join auth.users u on u.id = m.user_id
              where m.organization_id = p_org and lower(u.email) = addr) then
    raise exception 'that person is already a member';
  end if;

  select i.id into id from public.organization_invitations i
   where i.organization_id = p_org and lower(i.email) = addr
     and i.accepted_at is null and i.revoked_at is null
     and (i.expires_at is null or i.expires_at > now());
  if id is not null then
    raise exception 'that person already has an open invitation'
      using hint = 'Revoke it first to invite them with another role.';
  end if;

  insert into public.organization_invitations
    (organization_id, email, role, invited_by, invited_by_email)
  values (p_org, addr, p_role, auth.uid(), auth.jwt() ->> 'email')
  returning organization_invitations.id into id;
  return id;
end $$;

create or replace function public.revoke_invitation(p_invitation uuid)
returns void
language plpgsql security definer
set search_path = ''
as $$
declare
  org uuid;
begin
  select i.organization_id into org from public.organization_invitations i
   where i.id = p_invitation;
  if org is null or not public.auth_is_admin(org) then
    raise exception 'there is no such invitation' using errcode = '42501';
  end if;
  update public.organization_invitations
     set revoked_at = now()
   where id = p_invitation and accepted_at is null and revoked_at is null;
end $$;

create or replace function public.set_member_role(p_org uuid, p_user uuid, p_role public.org_role)
returns void
language plpgsql security definer
set search_path = ''
as $$
declare
  n integer;
  was public.org_role;
begin
  if not public.auth_is_admin(p_org) then
    raise exception 'only owners and administrators can change a role' using errcode = '42501';
  end if;

  select m.role into was from public.organization_members m
   where m.organization_id = p_org and m.user_id = p_user;
  if was is null then
    raise exception 'that person is not a member';
  end if;
  if was = p_role then
    return;
  end if;

  -- The guard (0024) decides: not yourself, owners only by owners, never
  -- the last owner.
  update public.organization_members
     set role = p_role
   where organization_id = p_org and user_id = p_user;
  get diagnostics n = row_count;
  if n = 0 then
    raise exception 'the role was not changed';
  end if;

  delete from public.member_access where org_id = p_org and user_id = p_user;
  perform public.apply_role_defaults(p_org, p_user, p_role);
end $$;

create or replace function public.remove_member(p_org uuid, p_user uuid)
returns void
language plpgsql security definer
set search_path = ''
as $$
declare
  n integer;
begin
  if not public.auth_is_admin(p_org) then
    raise exception 'only owners and administrators can remove somebody' using errcode = '42501';
  end if;
  delete from public.organization_members
   where organization_id = p_org and user_id = p_user;
  get diagnostics n = row_count;
  if n = 0 then
    raise exception 'that person is not a member';
  end if;
  delete from public.member_access where org_id = p_org and user_id = p_user;
end $$;

revoke all on function public.invite_member(uuid, text, public.org_role) from public, anon;
revoke all on function public.revoke_invitation(uuid) from public, anon;
revoke all on function public.set_member_role(uuid, uuid, public.org_role) from public, anon;
revoke all on function public.remove_member(uuid, uuid) from public, anon;
grant execute on function public.invite_member(uuid, text, public.org_role) to authenticated;
grant execute on function public.revoke_invitation(uuid) to authenticated;
grant execute on function public.set_member_role(uuid, uuid, public.org_role) to authenticated;
grant execute on function public.remove_member(uuid, uuid) to authenticated;

-- The client reads these tables and writes neither.
revoke insert, update, delete, truncate on public.organization_members from authenticated, anon;
revoke insert, update, delete, truncate on public.organization_invitations from authenticated, anon;
