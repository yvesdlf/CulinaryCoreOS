// ---------------------------------------------------------------------------
// Costs are read through their gates
// ---------------------------------------------------------------------------
// Since migration 0157 a signed-in user cannot read the cost and price
// columns of products, recipes, sub-recipes, their lines or stock movements
// directly: `select *` on those tables is refused. The figures come from
// gated views that return rows only where the caller holds the section:
//
//   recipe_costs, recipe_line_costs, sub_recipe_costs,
//   sub_recipe_line_costs, product_costs, stock_movement_costs   COSTS
//   product_buying_prices                                       SUPPLIER_PRICES
//
// So every read here names its columns, and the costs are fetched beside the
// rows and merged by id. Someone without the section gets no cost rows; the
// mappers then fill their usual defaults and the screens hide the columns
// (see `useCostAccess`).
//
// The column lists mirror `public.protected_columns`. A column added to one
// of these tables is invisible to the app until it is listed here and
// granted in a migration; supabase/tests/95_cost_isolation.sql fails if the
// grant is forgotten.
// ---------------------------------------------------------------------------

import { requireSupabase } from "@/lib/supabase";
import { fail, fetchAllPages } from "./_shared";

export const PRODUCT_COLUMNS = [
  "id", "category", "supplier", "name", "brand", "pack_qty", "pack_unit",
  "units_per_pack", "units_per_pack_unit", "total_qty", "total_unit",
  "gross_qty", "gross_unit", "waste_qty", "waste_unit", "nett_qty", "nett_unit",
  "ref_percent", "yield_percent", "status", "fat_g", "carbs_g", "protein_g",
  "vit_a_mg", "vit_c_mg", "calcium_mg", "iron_mg", "sodium_mg", "kcal",
  "created_at", "updated_at", "allergens", "org_id", "allergens_need_review",
  "allergen_review_note", "version", "par_level", "reorder_point", "stock_unit",
  "supplier_id", "density_g_per_ml", "custom_fields",
].join(",");

export const RECIPE_COLUMNS = [
  "id", "name", "category", "status", "yield_qty", "yield_unit",
  "price_incl_vat", "price_excl_vat", "currency", "fat_g", "carbs_g",
  "protein_g", "vit_a_mg", "vit_c_mg", "calcium_mg", "iron_mg", "sodium_mg",
  "kcal", "gluten_free", "dairy_free", "vegetarian", "vegan", "nuts_free",
  "soy_free", "sulfites_free", "version", "created_at", "updated_at",
  "allergens", "org_id", "waste_percent", "inflation_percent", "tax_percent",
  "menu_price", "price_incl_tax", "method", "prep_minutes", "cook_minutes",
  "internal_notes", "custom_fields",
].join(",");

export const SUB_RECIPE_COLUMNS = [
  "id", "name", "category", "status", "batch_yield_qty", "batch_yield_unit",
  "security_margin_percent", "fat_g", "carbs_g", "protein_g", "vit_a_mg",
  "vit_c_mg", "calcium_mg", "iron_mg", "sodium_mg", "kcal", "version",
  "created_at", "updated_at", "allergens", "org_id", "waste_percent",
  "inflation_percent", "tax_percent", "method", "prep_minutes",
  "cook_minutes", "internal_notes",
].join(",");

export const RECIPE_LINE_COLUMNS = [
  "id", "recipe_id", "line_number", "product_id", "sub_recipe_id", "nett_qty",
  "nett_unit", "ref_percent", "gross_qty", "gross_unit", "org_id",
].join(",");

export const SUB_RECIPE_LINE_COLUMNS = [
  "id", "sub_recipe_id", "line_number", "product_id", "child_sub_recipe_id",
  "nett_qty", "nett_unit", "ref_percent", "gross_qty", "gross_unit", "org_id",
].join(",");

export const STOCK_MOVEMENT_COLUMNS = [
  "id", "org_id", "product_id", "kind", "quantity", "unit", "reason", "note",
  "actor_id", "actor_email", "occurred_at", "created_at", "lot_id",
  "production_record_id", "business_unit_id", "location_id", "transfer_id",
].join(",");

type Row = Record<string, unknown> & { id: string };

/** One gated view, as a map from row id to its figures. */
async function gate(
  view: string,
  columns: string,
  filter?: { column: string; value: string },
): Promise<Map<string, Row>> {
  const db = requireSupabase();
  const rows = filter
    ? await (async () => {
        const { data, error } = await db.from(view).select(columns).eq(filter.column, filter.value);
        if (error) fail(`gate(${view})`, error);
        return (data ?? []) as unknown as Row[];
      })()
    : await fetchAllPages<any>(
        (from, to) => db.from(view).select(columns).order("id").range(from, to),
        `gate(${view})`,
      );
  return new Map(rows.map((r) => [r.id, r]));
}

function merge<T extends Row>(rows: T[], ...maps: Map<string, Row>[]): T[] {
  return rows.map((r) => {
    let out: T = r;
    for (const m of maps) {
      const extra = m.get(r.id);
      if (extra) out = { ...out, ...extra, id: r.id } as T;
    }
    return out;
  });
}

export async function withProductCosts<T extends Row>(rows: T[], onlyId?: string): Promise<T[]> {
  const filter = onlyId ? { column: "id", value: onlyId } : undefined;
  const [costs, prices] = await Promise.all([
    gate("product_costs", "id,nett_price_per_unit,gross_price_per_unit", filter),
    gate("product_buying_prices", "id,buying_price_per_pack,buying_price_per_unit", filter),
  ]);
  return merge(rows, costs, prices);
}

type WithLines<L extends string> = Row & { [K in L]?: Row[] };

export async function withRecipeCosts<T extends WithLines<"recipe_lines">>(
  rows: T[],
  onlyId?: string,
): Promise<T[]> {
  const [costs, lines] = await Promise.all([
    gate(
      "recipe_costs",
      "id,total_cost,total_cost_with_margin,gross_contribution_margin,food_cost_percent,total_cog,gross_profit,gross_profit_percent,waste_amount,inflation_amount",
      onlyId ? { column: "id", value: onlyId } : undefined,
    ),
    gate(
      "recipe_line_costs",
      "id,cost_per_unit,line_cost",
      onlyId ? { column: "recipe_id", value: onlyId } : undefined,
    ),
  ]);
  return merge(rows, costs).map((r) => ({
    ...r,
    recipe_lines: r.recipe_lines ? merge(r.recipe_lines, lines) : r.recipe_lines,
  }));
}

export async function withSubRecipeCosts<T extends WithLines<"sub_recipe_lines">>(
  rows: T[],
  onlyId?: string,
): Promise<T[]> {
  const [costs, lines] = await Promise.all([
    gate("sub_recipe_costs", "id,total_cost,cost_per_unit",
      onlyId ? { column: "id", value: onlyId } : undefined),
    gate("sub_recipe_line_costs", "id,cost_per_unit,line_cost",
      onlyId ? { column: "sub_recipe_id", value: onlyId } : undefined),
  ]);
  return merge(rows, costs).map((r) => ({
    ...r,
    sub_recipe_lines: r.sub_recipe_lines ? merge(r.sub_recipe_lines, lines) : r.sub_recipe_lines,
  }));
}

/** Stock movements with their unit cost, for those who may see it. */
export async function withMovementCosts<T extends Row>(rows: T[]): Promise<T[]> {
  if (rows.length === 0) return rows;
  const db = requireSupabase();
  const ids = rows.map((r) => r.id);
  const out = new Map<string, Row>();
  // In chunks: a URL holding a thousand ids is longer than a proxy accepts.
  for (let i = 0; i < ids.length; i += 200) {
    const { data, error } = await db
      .from("stock_movement_costs")
      .select("id,unit_cost")
      .in("id", ids.slice(i, i + 200));
    if (error) fail("withMovementCosts", error);
    for (const r of (data ?? []) as unknown as Row[]) out.set(r.id, r);
  }
  return merge(rows, out);
}
