-- ---------------------------------------------------------------------------
-- A cost is read through a gate
-- ---------------------------------------------------------------------------
-- docs/PERMISSIONS_COST_PAYROLL_DESIGN.md, §5.
--
-- Until now any member of a venue could read every recipe cost, every
-- ingredient price and every buying price with one query, whatever the
-- screen showed. A cook is to see the recipes and the prep lists, and not
-- what anything costs (SRS USR-FUNC-002).
--
-- Row-level security decides which rows a person reads, not which columns.
-- So:
--
--   1. The cost and price columns are no longer readable by `authenticated`
--      at all: SELECT on the table is revoked and granted again on every
--      other column. INSERT and UPDATE grants are unchanged.
--
--   2. Each cost has a gated view, owned by the migration role, that returns
--      the figures only for venues where the caller holds the section:
--        recipe_costs, recipe_line_costs, sub_recipe_costs,
--        sub_recipe_line_costs, product_costs, stock_movement_costs  COSTS
--        product_buying_prices                                     SUPPLIER_PRICES
--      Owners and the people granted the section read costs from these.
--
--   3. Whole tables that are nothing but prices take a restrictive policy:
--      product_suppliers, supplier_prices, contract_prices, rfq_quotes need
--      SUPPLIER_PRICES as well as what they needed before.
--
--   4. The seven invoker views and the functions that read a cost column
--      read it from the gated views instead, so a caller without COSTS gets
--      null where the cost was, and everything else as before.
--
--   5. A write by someone without COSTS cannot change a cost: a trigger puts
--      back the stored figure (or, on a new row, the default). A stock
--      movement recorded by someone without COSTS is costed at the catalogue
--      price, as the screens do for those who can see it.
--
-- Realtime: Supabase filters each change by the subscriber's column
-- privileges (realtime.apply_rls uses has_column_privilege), so the revoke
-- also removes the costs from realtime payloads. Nothing else is needed.
--
-- Reversible: a GRANT SELECT on the columns undoes 1, and dropping the
-- views, policies and triggers undoes the rest. Dropping the columns from
-- the base tables (moving the figures to their own tables) is a later,
-- separate proposal that needs the owner's approval.
--
-- A column added later to one of these tables is not readable until it is
-- granted. supabase/tests/95_cost_isolation.sql fails if that happens.
-- ---------------------------------------------------------------------------

-- ── 1. Column privileges ────────────────────────────────────────────────────

create table if not exists public.protected_columns (
  table_name  text not null,
  column_name text not null,
  section     text not null references public.app_sections(code),
  primary key (table_name, column_name)
);

comment on table public.protected_columns is
  'Columns that signed-in users cannot read directly. Read them from the gated views (0157).';

insert into public.protected_columns (table_name, column_name, section) values
  ('recipes', 'total_cost', 'COSTS'),
  ('recipes', 'total_cost_with_margin', 'COSTS'),
  ('recipes', 'gross_contribution_margin', 'COSTS'),
  ('recipes', 'food_cost_percent', 'COSTS'),
  ('recipes', 'total_cog', 'COSTS'),
  ('recipes', 'gross_profit', 'COSTS'),
  ('recipes', 'gross_profit_percent', 'COSTS'),
  ('recipes', 'waste_amount', 'COSTS'),
  ('recipes', 'inflation_amount', 'COSTS'),
  ('recipe_lines', 'cost_per_unit', 'COSTS'),
  ('recipe_lines', 'line_cost', 'COSTS'),
  ('sub_recipes', 'total_cost', 'COSTS'),
  ('sub_recipes', 'cost_per_unit', 'COSTS'),
  ('sub_recipe_lines', 'cost_per_unit', 'COSTS'),
  ('sub_recipe_lines', 'line_cost', 'COSTS'),
  ('products', 'nett_price_per_unit', 'COSTS'),
  ('products', 'gross_price_per_unit', 'COSTS'),
  ('products', 'buying_price_per_pack', 'SUPPLIER_PRICES'),
  ('products', 'buying_price_per_unit', 'SUPPLIER_PRICES'),
  ('stock_movements', 'unit_cost', 'COSTS')
on conflict do nothing;

alter table public.protected_columns enable row level security;
grant select on public.protected_columns to authenticated;
drop policy if exists protected_columns_read on public.protected_columns;
create policy protected_columns_read on public.protected_columns
  for select to authenticated using (true);

do $$
declare
  t text;
  cols text;
begin
  for t in select distinct table_name from public.protected_columns loop
    select string_agg(format('%I', c.column_name), ', ' order by c.ordinal_position)
      into cols
      from information_schema.columns c
     where c.table_schema = 'public' and c.table_name = t
       and not exists (select 1 from public.protected_columns p
                        where p.table_name = t and p.column_name = c.column_name);

    execute format('revoke select on public.%I from authenticated, anon', t);
    execute format('grant select (%s) on public.%I to authenticated', cols, t);
  end loop;
end $$;

-- ── 2. Gated views ──────────────────────────────────────────────────────────
-- Owner rights, so they read the columns; security_barrier, so no filter a
-- caller adds runs before the gate. "(select …)" makes the gate one call per
-- query, not one per row.

create or replace view public.recipe_costs with (security_barrier) as
  select r.id, r.org_id, r.total_cost, r.total_cost_with_margin,
         r.gross_contribution_margin, r.food_cost_percent, r.total_cog,
         r.gross_profit, r.gross_profit_percent, r.waste_amount, r.inflation_amount
    from public.recipes r
   where r.org_id = any ((select public.auth_section_orgs('COSTS'))::uuid[]);

create or replace view public.recipe_line_costs with (security_barrier) as
  select l.id, l.recipe_id, l.org_id, l.cost_per_unit, l.line_cost
    from public.recipe_lines l
   where l.org_id = any ((select public.auth_section_orgs('COSTS'))::uuid[]);

create or replace view public.sub_recipe_costs with (security_barrier) as
  select s.id, s.org_id, s.total_cost, s.cost_per_unit
    from public.sub_recipes s
   where s.org_id = any ((select public.auth_section_orgs('COSTS'))::uuid[]);

create or replace view public.sub_recipe_line_costs with (security_barrier) as
  select l.id, l.sub_recipe_id, l.org_id, l.cost_per_unit, l.line_cost
    from public.sub_recipe_lines l
   where l.org_id = any ((select public.auth_section_orgs('COSTS'))::uuid[]);

create or replace view public.product_costs with (security_barrier) as
  select p.id, p.org_id, p.nett_price_per_unit, p.gross_price_per_unit
    from public.products p
   where p.org_id = any ((select public.auth_section_orgs('COSTS'))::uuid[]);

create or replace view public.product_buying_prices with (security_barrier) as
  select p.id, p.org_id, p.buying_price_per_pack, p.buying_price_per_unit
    from public.products p
   where p.org_id = any ((select public.auth_section_orgs('SUPPLIER_PRICES'))::uuid[]);

-- Stock is read per outlet (0062); the cost of a movement follows the same
-- rule as the movement, and COSTS on top.
create or replace view public.stock_movement_costs with (security_barrier) as
  select m.id, m.org_id, m.business_unit_id, m.unit_cost
    from public.stock_movements m
   where m.org_id = any ((select public.auth_section_orgs('COSTS'))::uuid[])
     and (m.org_id = any ((select public.auth_section_orgs('INVENTORY'))::uuid[])
          or public.can_read_section('INVENTORY', m.org_id, m.business_unit_id));

revoke all on public.recipe_costs, public.recipe_line_costs, public.sub_recipe_costs,
              public.sub_recipe_line_costs, public.product_costs,
              public.product_buying_prices, public.stock_movement_costs
  from public, anon;
grant select on public.recipe_costs, public.recipe_line_costs, public.sub_recipe_costs,
                public.sub_recipe_line_costs, public.product_costs,
                public.product_buying_prices, public.stock_movement_costs
  to authenticated;

-- ── 3. Price tables ─────────────────────────────────────────────────────────

do $$
declare t text;
begin
  foreach t in array array['product_suppliers', 'supplier_prices', 'contract_prices', 'rfq_quotes'] loop
    execute format('drop policy if exists %I on public.%I', t || '_prices_granted', t);
    execute format(
      'create policy %I on public.%I as restrictive for select to authenticated
         using (public.can_read_section(''SUPPLIER_PRICES'', org_id))',
      t || '_prices_granted', t);
  end loop;
end $$;

-- contract_price_for answered anyone in the venue. Called by a person it now
-- needs SUPPLIER_PRICES; called from a trigger it still prices the line.
create or replace function public.contract_price_for(
  p_product uuid, p_supplier uuid, p_on date default current_date)
returns numeric
language sql stable security definer
set search_path = ''
as $$
  select cp.unit_price
  from public.contract_prices cp
  join public.contracts c on c.id = cp.contract_id
  where cp.product_id = p_product
    and c.supplier_id = p_supplier
    and c.org_id in (select public.auth_org_ids())
    and (pg_catalog.pg_trigger_depth() > 0
         or public.can_read_section('SUPPLIER_PRICES', c.org_id))
    and c.status in ('ACTIVE', 'EXPIRING')
    and p_on between cp.effective_from and coalesce(cp.effective_to, 'infinity'::date)
    and p_on >= c.starts_on
    and p_on <= coalesce(c.ends_on, 'infinity'::date)
  order by cp.effective_from desc
  limit 1;
$$;

-- ── 4. Views and functions that read a cost ─────────────────────────────────

create or replace view public.cost_of_goods_daily with (security_invoker = true) as
  select m.org_id,
         m.business_unit_id,
         (m.occurred_at at time zone 'UTC')::date as on_date,
         round(sum(-m.quantity * coalesce(c.unit_cost, 0)) filter (where m.kind = 'USAGE'), 5)::numeric(18,5) as used_cost,
         round(sum(-m.quantity * coalesce(c.unit_cost, 0)) filter (where m.kind = 'WASTE'), 5)::numeric(18,5) as wasted_cost,
         round(sum(-m.quantity * coalesce(c.unit_cost, 0)), 5)::numeric(18,5) as total_cost,
         count(*) filter (where c.unit_cost is null) as movements_with_no_cost
    from public.stock_movements m
    left join public.stock_movement_costs c on c.id = m.id
   where m.kind in ('USAGE', 'WASTE') and m.quantity < 0
   group by m.org_id, m.business_unit_id, (m.occurred_at at time zone 'UTC')::date;

create or replace view public.food_cost_variance with (security_invoker = true) as
  select p.org_id,
         p.id as product_id,
         p.name as product_name,
         p.category,
         coalesce(theo.qty, 0)::numeric(18,5) as theoretical_used,
         (coalesce(theo.qty, 0) * coalesce(pc.gross_price_per_unit, 0))::numeric(18,5) as theoretical_value,
         coalesce(cnt.adjustment, 0)::numeric(18,5) as count_adjustment,
         coalesce(cnt.counts, 0::bigint) as counts_behind_it,
         (coalesce(cnt.adjustment, 0) * coalesce(pc.gross_price_per_unit, 0))::numeric(18,5) as adjustment_value,
         cnt.last_counted_at,
         cnt.adjustment is null as never_counted,
         exists (select 1 from public.sales_lines sl
                  where sl.org_id = p.org_id and sl.recipe_id is null and sl.pos_item_code is not null
                    and not exists (select 1 from public.menu_items mi
                                     where mi.org_id = sl.org_id
                                       and lower(btrim(mi.pos_item_code)) = lower(btrim(sl.pos_item_code))))
           as sales_partly_unmapped
    from public.products p
    left join public.product_costs pc on pc.id = p.id
    left join (select m.product_id, -sum(m.quantity) as qty
                 from public.stock_movements m
                where m.kind = 'USAGE' and m.reason = 'sales'
                group by m.product_id) theo on theo.product_id = p.id
    left join (select m.product_id, sum(m.quantity) as adjustment, count(*) as counts,
                      max(m.occurred_at) as last_counted_at
                 from public.stock_movements m
                where m.kind = 'COUNT'
                group by m.product_id) cnt on cnt.product_id = p.id
   where theo.qty is not null or cnt.adjustment is not null;

create or replace view public.menu_item_pricing with (security_invoker = true) as
  select mi.org_id,
         m.id as menu_id,
         m.name as menu_name,
         m.business_unit_id,
         m.active_from,
         m.active_to,
         mi.id as menu_item_id,
         mi.pos_item_code,
         mi.is_available,
         mi.recipe_id,
         coalesce(mi.display_name, r.name) as item_name,
         coalesce(mi.category, r.category) as category,
         coalesce(mi.selling_price, r.menu_price) as price,
         case when mi.selling_price is not null then 'menu item'
              when r.menu_price is not null then 'recipe fallback'
              else 'unpriced' end as priced_by,
         rc.total_cost as recipe_cost,
         (coalesce(mi.selling_price, r.menu_price) - rc.total_cost)::numeric(18,5) as contribution,
         case when coalesce(mi.selling_price, r.menu_price) > 0
              then round(rc.total_cost / coalesce(mi.selling_price, r.menu_price) * 100, 1)
         end as food_cost_percent
    from public.menu_items mi
    join public.menus m on m.id = mi.menu_id
    left join public.recipes r on r.id = mi.recipe_id
    left join public.recipe_costs rc on rc.id = r.id;

create or replace view public.pour_cost with (security_invoker = true) as
  select p.id as product_id,
         p.org_id,
         p.name as product_name,
         p.stock_unit,
         pp.measure_size,
         pp.expected_loss_percent,
         pc.nett_price_per_unit as cost_per_stock_unit,
         p.pack_qty * p.units_per_pack as container_size,
         case when pp.measure_size > 0 and p.pack_qty is not null and p.units_per_pack is not null
              then floor(p.pack_qty * p.units_per_pack * (1 - pp.expected_loss_percent / 100.0) / pp.measure_size)
         end as measures_per_container,
         case when pc.nett_price_per_unit is not null
              then round(pc.nett_price_per_unit * pp.measure_size
                         / greatest(1 - pp.expected_loss_percent / 100.0, 0.000001), 5)
         end as cost_per_measure
    from public.product_pour pp
    join public.products p on p.id = pp.product_id
    left join public.product_costs pc on pc.id = p.id;

create or replace view public.product_landed_cost with (security_invoker = true) as
  select distinct on (ll.org_id, ll.product_id)
         ll.org_id,
         ll.product_id,
         ll.product_name,
         ll.received_on as landed_on,
         ll.receipt_reference,
         ll.unit_price as supplier_price,
         ll.landed_unit_cost,
         ll.uplift_percent,
         pc.gross_price_per_unit as catalogue_price
    from public.receipt_line_landed_cost ll
    left join public.product_costs pc on pc.id = ll.product_id
   where ll.product_id is not null and ll.unit_price is not null
   order by ll.org_id, ll.product_id, ll.received_on desc, ll.receipt_reference desc;

create or replace view public.production_usage_actual with (security_invoker = true) as
  select m.org_id,
         m.id as movement_id,
         m.occurred_at,
         (m.occurred_at at time zone 'UTC')::date as used_on,
         m.product_id,
         m.unit,
         -m.quantity as qty,
         c.unit_cost,
         m.lot_id,
         m.production_record_id
    from public.stock_movements m
    left join public.stock_movement_costs c on c.id = m.id
   where m.kind = 'USAGE' and m.org_id in (select public.auth_org_ids());

create or replace view public.stocktake_variance with (security_invoker = true) as
  select l.org_id,
         l.stocktake_id,
         s.reference,
         s.status,
         s.snapshot_at,
         l.id as stocktake_line_id,
         l.product_id,
         p.name as product_name,
         p.category,
         l.expected_qty,
         l.counted_qty,
         l.count_unit,
         case when l.counted_qty is null then null else l.counted_qty - l.expected_qty end as difference_qty,
         pc.gross_price_per_unit,
         case when l.counted_qty is null then null
              else ((l.counted_qty - l.expected_qty) * coalesce(pc.gross_price_per_unit, 0))::numeric(18,5)
         end as difference_value,
         l.counted_qty is null as not_counted
    from public.stocktake_lines l
    join public.stocktakes s on s.id = l.stocktake_id
    join public.products p on p.id = l.product_id
    left join public.product_costs pc on pc.id = p.id;

-- Functions: the same substitution, made on their current text so that
-- nothing else in them changes.
do $$
declare
  def text;
  fixed text;
begin
  -- production_variance: the catalogue price, from the gate.
  select pg_get_functiondef('public.production_variance'::regproc) into def;
  fixed := replace(def,
    'coalesce(j.weighted_cost, p.gross_price_per_unit, 0)',
    'coalesce(j.weighted_cost, (select pc.gross_price_per_unit from public.product_costs pc where pc.id = p.id), 0)');
  if fixed = def then raise exception 'production_variance: expected text not found'; end if;
  execute fixed;

  -- record_production: a correction copies the cost of what it reverses.
  select pg_get_functiondef(p.oid) into def
    from pg_proc p where p.proname = 'record_production' and p.pronamespace = 'public'::regnamespace;
  fixed := replace(def,
    'select m.product_id, ''USAGE'', -m.quantity, m.unit, m.unit_cost,',
    'select m.product_id, ''USAGE'', -m.quantity, m.unit,
           (select c.unit_cost from public.stock_movement_costs c where c.id = m.id),');
  if fixed = def then raise exception 'record_production: expected text not found'; end if;
  execute fixed;

end $$;

-- ── 5. A write without the section does not change a cost ───────────────────
-- Definer rights, to read the stored figure the caller cannot see. A write
-- with no user behind it (seeds, migrations, server jobs) is left alone.

create or replace function public.keep_costs_from_writers_without_them()
returns trigger
language plpgsql security definer
set search_path = ''
as $$
declare
  may_cost boolean;
  may_price boolean;
begin
  if auth.uid() is null then
    return new;
  end if;
  may_cost := public.can_write_section('COSTS', new.org_id);
  may_price := public.can_write_section('SUPPLIER_PRICES', new.org_id);
  if may_cost and may_price then
    return new;
  end if;

  if tg_table_name = 'recipes' and not may_cost then
    if tg_op = 'UPDATE' then
      new.total_cost := old.total_cost; new.total_cost_with_margin := old.total_cost_with_margin;
      new.gross_contribution_margin := old.gross_contribution_margin;
      new.food_cost_percent := old.food_cost_percent; new.total_cog := old.total_cog;
      new.gross_profit := old.gross_profit; new.gross_profit_percent := old.gross_profit_percent;
      new.waste_amount := old.waste_amount; new.inflation_amount := old.inflation_amount;
    else
      new.total_cost := 0; new.total_cost_with_margin := 0; new.gross_contribution_margin := 0;
      new.food_cost_percent := 0; new.total_cog := 0; new.gross_profit := 0;
      new.gross_profit_percent := 0; new.waste_amount := 0; new.inflation_amount := 0;
    end if;
  elsif tg_table_name = 'sub_recipes' and not may_cost then
    if tg_op = 'UPDATE' then
      new.total_cost := old.total_cost; new.cost_per_unit := old.cost_per_unit;
    else
      new.total_cost := 0; new.cost_per_unit := 0;
    end if;
  elsif tg_table_name in ('recipe_lines', 'sub_recipe_lines') and not may_cost then
    if tg_op = 'UPDATE' then
      new.cost_per_unit := old.cost_per_unit; new.line_cost := old.line_cost;
    else
      new.cost_per_unit := null; new.line_cost := null;
    end if;
  elsif tg_table_name = 'products' then
    if not may_cost then
      if tg_op = 'UPDATE' then
        new.nett_price_per_unit := old.nett_price_per_unit;
        new.gross_price_per_unit := old.gross_price_per_unit;
      else
        new.nett_price_per_unit := null; new.gross_price_per_unit := null;
      end if;
    end if;
    if not may_price then
      if tg_op = 'UPDATE' then
        new.buying_price_per_pack := old.buying_price_per_pack;
        new.buying_price_per_unit := old.buying_price_per_unit;
      else
        new.buying_price_per_pack := null; new.buying_price_per_unit := null;
      end if;
    end if;
  elsif tg_table_name = 'stock_movements' and not may_cost then
    if tg_op = 'UPDATE' then
      new.unit_cost := old.unit_cost;
    else
      -- What the screens send for those who can see it: the catalogue price.
      select p.gross_price_per_unit into new.unit_cost
        from public.products p where p.id = new.product_id;
    end if;
  end if;
  return new;
end $$;

do $$
declare t text;
begin
  foreach t in array array['recipes', 'sub_recipes', 'recipe_lines', 'sub_recipe_lines',
                           'products', 'stock_movements'] loop
    execute format('drop trigger if exists %I on public.%I', 'zz_' || t || '_costs_need_the_section', t);
    -- "zz": after the other BEFORE triggers, so a cost they derive is also kept.
    execute format(
      'create trigger %I before insert or update on public.%I
         for each row execute function public.keep_costs_from_writers_without_them()',
      'zz_' || t || '_costs_need_the_section', t);
  end loop;
end $$;
