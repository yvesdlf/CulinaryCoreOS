-- ---------------------------------------------------------------------------
-- Costs, supplier prices and pay are granted, not assumed
-- ---------------------------------------------------------------------------
-- docs/PERMISSIONS_COST_PAYROLL_DESIGN.md, §2.
--
-- Three new sections:
--   COSTS            what a recipe, a sub-recipe, an ingredient or a stock
--                    movement costs. SRS USR-FUNC-002 "View recipe costs".
--   SUPPLIER_PRICES  what a supplier charges: buying prices, supplier price
--                    lists, contract prices, quotes. "View supplier prices".
--   PAY_APPROVE      approving a payroll run (0160).
--
-- The payroll permissions map onto levels the system already has:
--   view own   not a grant: every employee reads their own approved payslip
--              (my_payslips, 0160);
--   view all   PAY = READ;
--   edit       PAY = WRITE;
--   approve    PAY_APPROVE = WRITE, and never the person who built the run.
-- access_level keeps its three values: the max() rule in auth_section_level
-- and every "= 'WRITE'" depend on its order.
--
-- What a new member gets (seed_member_access):
--   PAY, PAY_APPROVE        NONE for every role. OWNER holds everything.
--   COSTS, SUPPLIER_PRICES  ADMIN and CHEF: WRITE. VIEWER: NONE.
--   PURCHASING              VIEWER: NONE (was READ). Orders carry prices.
-- A cook is a VIEWER: recipes, sub-recipes, prep and production to read;
-- no costs, no supplier prices, no orders, no pay.
--
-- Existing members keep what they had, and ADMIN and CHEF members are given
-- COSTS and SUPPLIER_PRICES now, so nobody loses a figure they could see
-- yesterday. Existing VIEWERs keep any PURCHASING grant they hold: removing
-- it is an owner's decision about a person, not a migration's.
--
-- Idempotent: the sections and the backfill use "on conflict do nothing".
-- ---------------------------------------------------------------------------

insert into public.app_sections (code, name, description, sort_order, is_core) values
  ('COSTS', 'Costs',
   'What recipes, ingredients and stock cost. Without it the recipes are readable and the costs are not.',
   96, false),
  ('SUPPLIER_PRICES', 'Supplier prices',
   'What suppliers charge: buying prices, price lists, contracts and quotes.',
   97, false),
  ('PAY_APPROVE', 'Approve payroll',
   'Approving a payroll run before it is exported. Never the person who built it.',
   98, false)
on conflict (code) do nothing;

create or replace function public.seed_member_access()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  s record;
  lvl public.access_level;
begin
  if new.role = 'OWNER' then
    return new;
  end if;

  -- Defaults for the person just admitted, not an edit of somebody's
  -- access: the grid's guard accepts exactly these rows (0081).
  perform set_config('ccos.seeding_access_for', new.user_id::text, true);

  for s in select code from public.app_sections loop
    lvl := case
      -- Pay is granted by a person, never by a role (0064, 0156).
      when s.code in ('PAY', 'PAY_APPROVE') then 'NONE'::public.access_level
      when new.role = 'ADMIN' then 'WRITE'::public.access_level
      when new.role = 'CHEF' then
        case
          when s.code = 'ADMIN' then 'NONE'::public.access_level
          when s.code = 'PARAMETERS' then 'READ'::public.access_level
          else 'WRITE'::public.access_level
        end
      else
        -- VIEWER: read what the kitchen works from; nothing about money.
        case
          when s.code in ('ADMIN', 'HR_CASES', 'COSTS', 'SUPPLIER_PRICES', 'PURCHASING')
            then 'NONE'::public.access_level
          else 'READ'::public.access_level
        end
    end;

    if lvl <> 'NONE' then
      insert into public.member_access (org_id, user_id, section_code, level)
      values (new.organization_id, new.user_id, s.code, lvl)
      on conflict (org_id, user_id, section_code) where business_unit_id is null
        do nothing;
    end if;
  end loop;
  return new;
end;
$$;

-- Existing admins and chefs keep seeing costs and prices.
insert into public.member_access (org_id, user_id, section_code, level)
select m.organization_id, m.user_id, s.code, 'WRITE'
  from public.organization_members m
 cross join (values ('COSTS'), ('SUPPLIER_PRICES')) as s(code)
 where m.role in ('ADMIN', 'CHEF')
on conflict (org_id, user_id, section_code) where business_unit_id is null
  do nothing;

/*
 * The venues where the caller may read a section, venue-wide. For a filter
 * written "org_id = any ((select ...))", which Postgres evaluates once per
 * query rather than once per row.
 */
create or replace function public.auth_section_orgs(p_section text)
returns uuid[]
language sql stable security definer
set search_path = ''
as $$
  select coalesce(array_agg(o), '{}'::uuid[])
    from (select public.auth_org_ids() as o) x
   where public.can_read_section(p_section, x.o);
$$;

revoke all on function public.auth_section_orgs(text) from public, anon;
grant execute on function public.auth_section_orgs(text) to authenticated;

-- Each section belongs to exactly one pack (0062 entitlements): costs come
-- with the kitchen, supplier prices with supply, approving pay with people.
insert into public.plan_sections (plan_code, section_code) values
  ('KITCHEN', 'COSTS'), ('SUPPLY', 'SUPPLIER_PRICES'), ('PEOPLE', 'PAY_APPROVE')
on conflict do nothing;
