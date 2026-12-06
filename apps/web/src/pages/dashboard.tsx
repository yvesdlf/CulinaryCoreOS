// ---------------------------------------------------------------------------
// Food cost summary — the dashboard
// ---------------------------------------------------------------------------
// This replaces the workbook's Food Cost Summary sheet, which is the one page
// the venue actually opens. It answers a single question across the whole
// menu: which dishes are off target, and what would put them back?
//
// It reported hardcoded counts before — "20 products, 5 recipes" against a
// catalogue of 1.102 and 115. A dashboard that is decorative is worse than no
// dashboard, because it is the page people trust without checking.
//
// Everything here is derived at render time from the same stores the lists
// read. There is no separate summary to fall out of step with the dishes.
// ---------------------------------------------------------------------------

import { useCallback, useEffect, useMemo, useState, type ReactNode } from "react";
import { useFoodCostTarget, useVenueStore } from "@/stores/venue-store";
import { Link } from "react-router-dom";
import { Package, ChefHat, Layers, ArrowRight, TriangleAlert, LayoutGrid } from "lucide-react";
import type { Recipe } from "@ccos/shared";
import type Decimal from "decimal.js";

import { PageHeader } from "@/components/layout/page-header";
import { VenueLine, UnitTiles } from "@/components/shared/overview-tiles";
import { FinancialComparison } from "@/components/shared/financial-comparison";
import { SalesPace } from "@/components/shared/sales-pace";
import { LayoutEditor } from "@/components/shared/layout-editor";
import { DASHBOARD_TILES, applyLayout } from "@/engine/screen-layout";
import { fetchMyLayout, type SavedLayout } from "@/data/layouts";
import {
  fetchVenueOverview, fetchUnitOverview,
  type VenueOverview, type UnitOverview,
} from "@/data/repository";
import { isSupabaseConfigured } from "@/lib/supabase";
import {
  Card,
  CardContent,
  CardDescription,
  CardHeader,
  CardTitle,
} from "@/components/ui/card";
import { Button } from "@/components/ui/button";
import {
  Table,
  TableHeader,
  TableBody,
  TableRow,
  TableHead,
  TableCell,
} from "@/components/ui/table";
import { CurrencyDisplay } from "@/components/shared/currency-display";
import { FoodCostIndicator } from "@/components/shared/food-cost-indicator";
import { useProductStore } from "@/stores/product-store";
import { useRecipeStore } from "@/stores/recipe-store";
import { useSubRecipeStore } from "@/stores/sub-recipe-store";
import { findUnverifiedAllergens } from "@/engine/allergen-review";
import {
  calculateRecommendedPrice,
  roundToNearest,
  toDecimal,
} from "@/engine/cost-engine";
import {
  priceRoundingStep,
} from "@/lib/constants";

/** How many off-target dishes to list before pointing at the full list. */
const SHOWN = 10;

interface OffTarget {
  recipe: Recipe;
  /** Price that would hit the target food cost, rounded for a menu. */
  suggested: string;
  /** Signed gap in percentage points; negative means cheap, not expensive. */
  gap: number;
}

export function DashboardPage() {
  /*
   * Loaded beside the catalogue rather than instead of it: a venue with no
   * database configured still gets the food-cost page off the mock catalogue,
   * which is what `isSupabaseConfigured` has guarded since the first commit.
   */
  const [venue, setVenue] = useState<VenueOverview | null>(null);
  const [units, setUnits] = useState<UnitOverview[]>([]);

  // The layout: the reader's own, else their role's default, else the app's.
  const [layout, setLayout] = useState<SavedLayout | null>(null);
  const [editing, setEditing] = useState(false);
  const reloadLayout = useCallback(() => {
    if (!isSupabaseConfigured) return;
    fetchMyLayout("DASHBOARD").then(setLayout).catch(() => setLayout(null));
  }, []);
  useEffect(reloadLayout, [reloadLayout]);
  const shown = applyLayout(DASHBOARD_TILES, layout?.items ?? null);

  useEffect(() => {
    if (!isSupabaseConfigured) return;
    let live = true;
    void Promise.all([fetchVenueOverview(), fetchUnitOverview()])
      .then(([v, u]) => { if (live) { setVenue(v); setUnits(u); } })
      .catch(() => {
        /*
         * The overview failing must not take the food-cost page with it. A
         * venue whose grants are half set up should still see its menu.
         */
        if (live) { setVenue(null); setUnits([]); }
      });
    return () => { live = false; };
  }, []);

  const products = useProductStore((s) => s.products);
  const recipes = useRecipeStore((s) => s.recipes);
  const subRecipes = useSubRecipeStore((s) => s.subRecipes);

  const { target, tolerance } = useFoodCostTarget();
  const currency = useVenueStore((v) => v.settings.currency);
  const step = priceRoundingStep(currency);
  const upper = target + tolerance;
  const lower = target - tolerance;

  const summary = useMemo(() => {
    // A dish with no price cannot have a food cost, so it is counted as
    // unpriced rather than folded in as 0% and quietly flattering the average.
    const priced = recipes.filter((r) => Number(r.pricing.menuPrice) > 0);

    const offTarget: OffTarget[] = priced
      .filter(
        (r) =>
          r.pricing.foodCostPercent > upper ||
          r.pricing.foodCostPercent < lower,
      )
      .map((recipe) => ({
        recipe,
        suggested: roundToNearest(
          calculateRecommendedPrice(
            recipe.pricing.totalCog,
            target,
          ),
          step,
        ).toFixed(0),
        gap: recipe.pricing.foodCostPercent - target,
      }))
      // Worst first: the dish losing the most money is the one to look at.
      .sort((a, b) => b.gap - a.gap);

    // Weighted by cost, not a mean of percentages. Averaging the percentages
    // would let a Rp 20.000 side dish count as much as a Rp 2.500.000 platter.
    const totalCog = priced.reduce(
      (acc, r) => acc.plus(toDecimal(r.pricing.totalCog)),
      toDecimal(0),
    );
    const totalRevenue = priced.reduce(
      (acc, r) => acc.plus(toDecimal(r.pricing.menuPrice)),
      toDecimal(0),
    );
    const blended = totalRevenue.greaterThan(0)
      ? totalCog.dividedBy(totalRevenue).times(100).toNumber()
      : 0;

    return {
      priced,
      unpriced: recipes.length - priced.length,
      offTarget,
      onTarget: priced.length - offTarget.length,
      blended,
      // Ingredients whose allergen list was inferred from a name rather than
      // read off the product, and the dishes that inherit one.
      needsReview: products.filter((p) => p.allergensNeedReview).length,
      /*
       * The venue's categories are its menu sections — Sunset Menu, Caviar
       * Menu, Sharing Platter — so this is menu engineering, not a taxonomy
       * report. It answers which part of the menu is dragging, which reading
       * 115 rows one at a time does not.
       *
       * Weighted per section for the same reason the headline is: a section
       * average would let one cheap side dish offset a platter.
       */
      sections: [
        ...priced
          .reduce((map, r) => {
            const s = map.get(r.category) ?? {
              category: r.category,
              dishes: 0,
              cog: toDecimal(0),
              revenue: toDecimal(0),
              offTarget: 0,
            };
            s.dishes++;
            s.cog = s.cog.plus(toDecimal(r.pricing.totalCog));
            s.revenue = s.revenue.plus(toDecimal(r.pricing.menuPrice));
            if (
              r.pricing.foodCostPercent > upper ||
              r.pricing.foodCostPercent < lower
            ) {
              s.offTarget++;
            }
            map.set(r.category, s);
            return map;
          }, new Map<string, { category: string; dishes: number; cog: Decimal; revenue: Decimal; offTarget: number }>())
          .values(),
      ]
        .map((s) => ({
          ...s,
          percent: s.revenue.greaterThan(0)
            ? s.cog.dividedBy(s.revenue).times(100).toNumber()
            : 0,
        }))
        .sort((a, b) => b.percent - a.percent),
      dishesAffected: recipes.filter(
        (r) =>
          findUnverifiedAllergens(r.ingredientLines, { products, subRecipes })
            .length > 0,
      ).length,
    };
  }, [recipes, products, subRecipes, upper, lower, target, step]);

  // D3: the dashboard is a list of tiles in an order a role's default or a
  // person's own layout chooses (0143). Each tile keeps its own gate — the
  // money tiles render nothing for somebody without money — so a layout can
  // hide a tile but never show one its reader may not see.
  const tiles: Record<string, ReactNode> = {
    money: venue && <FinancialComparison maySeeMoney={venue.maySeeMoney} />,
    pace: venue && <SalesPace maySeeMoney={venue.maySeeMoney} />,
    venue: venue && <VenueLine venue={venue} />,
    units: venue && <UnitTiles units={units} />,
    "food-cost": (
      <section>
          <h2 className="mb-3 border-t pt-6 text-sm font-medium">
            Food cost across the menu, against a {target}% target
          </h2>

          {/* ── Headline figures ──────────────────────────────────────────────── */}
          <div className="mb-6 grid gap-4 sm:grid-cols-2 lg:grid-cols-4">
            <Card>
              <CardHeader>
                <CardDescription>Blended food cost</CardDescription>
                <CardTitle className="text-3xl tabular-nums">
                  {summary.blended.toFixed(1)}%
                </CardTitle>
              </CardHeader>
              <CardContent>
                <p className="text-xs text-muted-foreground">
                  Total cost over total menu price, across {summary.priced.length}{" "}
                  priced dishes
                </p>
              </CardContent>
            </Card>

            <Card>
              <CardHeader>
                <CardDescription>On target</CardDescription>
                <CardTitle className="text-3xl tabular-nums">
                  {summary.onTarget}
                  <span className="text-base font-normal text-muted-foreground">
                    {" "}
                    / {summary.priced.length}
                  </span>
                </CardTitle>
              </CardHeader>
              <CardContent>
                <p className="text-xs text-muted-foreground">
                  Within {lower}–{upper}%
                </p>
              </CardContent>
            </Card>

            <Card>
              <CardHeader>
                <CardDescription>Needs repricing</CardDescription>
                <CardTitle className="text-3xl tabular-nums">
                  {summary.offTarget.length}
                </CardTitle>
              </CardHeader>
              <CardContent>
                <p className="text-xs text-muted-foreground">
                  Outside the target band in either direction
                </p>
              </CardContent>
            </Card>

            <Card>
              <CardHeader>
                <CardDescription>Allergens to verify</CardDescription>
                <CardTitle className="text-3xl tabular-nums">
                  {summary.needsReview}
                </CardTitle>
              </CardHeader>
              <CardContent>
                <p className="mb-3 text-xs text-muted-foreground">
                  {/* The count that matters is dishes, not ingredients: one
                      unchecked jar can reach a dozen plates. */}
                  Inferred from the name, not read off the product — affecting{" "}
                  {summary.dishesAffected}{" "}
                  {summary.dishesAffected === 1 ? "dish" : "dishes"}
                </p>
                <Button
                  variant="outline"
                  size="sm"
                  nativeButton={false}
                  render={<Link to="/products?review=1" />}
                >
                  Review
                  <ArrowRight className="ml-1 size-3" aria-hidden="true" />
                </Button>
              </CardContent>
            </Card>
          </div>

          {/* ── Off-target dishes ─────────────────────────────────────────────── */}
          <Card className="mb-6">
            <CardHeader>
              <CardTitle className="flex items-center gap-2 text-base">
                <TriangleAlert className="size-4 text-status-warning" aria-hidden="true" />
                Dishes outside the target band
              </CardTitle>
              <CardDescription>
                Suggested price is what would hit {target}% food
                cost, rounded to the nearest{" "}
                {step.toLocaleString("id-ID")}. It excludes tax —
                the guest price is higher.
              </CardDescription>
            </CardHeader>
            <CardContent>
              {summary.offTarget.length === 0 ? (
                <p className="py-6 text-center text-sm text-muted-foreground">
                  Every priced dish is within {lower}–{upper}%.
                </p>
              ) : (
                <>
                  <Table>
                    <TableHeader>
                      <TableRow>
                        <TableHead>Dish</TableHead>
                        <TableHead>Category</TableHead>
                        <TableHead className="text-right">Cost</TableHead>
                        <TableHead className="text-right">Menu price</TableHead>
                        <TableHead className="text-right">Food cost</TableHead>
                        <TableHead className="text-right">
                          Suggested at {target}%
                        </TableHead>
                      </TableRow>
                    </TableHeader>
                    <TableBody>
                      {summary.offTarget.slice(0, SHOWN).map(({ recipe, suggested }) => (
                        <TableRow key={recipe.id}>
                          <TableCell>
                            <Link
                              to={`/recipes/${recipe.id}`}
                              className="font-medium underline-offset-4 hover:underline"
                            >
                              {recipe.name}
                            </Link>
                          </TableCell>
                          <TableCell className="text-muted-foreground">
                            {recipe.category}
                          </TableCell>
                          <TableCell className="text-right">
                            <CurrencyDisplay value={recipe.pricing.totalCog} />
                          </TableCell>
                          <TableCell className="text-right">
                            <CurrencyDisplay value={recipe.pricing.menuPrice} />
                          </TableCell>
                          <TableCell className="text-right">
                            <FoodCostIndicator value={recipe.pricing.foodCostPercent} />
                          </TableCell>
                          <TableCell className="text-right font-medium">
                            <CurrencyDisplay value={suggested} />
                          </TableCell>
                        </TableRow>
                      ))}
                    </TableBody>
                  </Table>
                  {summary.offTarget.length > SHOWN && (
                    <p className="mt-3 text-sm text-muted-foreground">
                      Showing the {SHOWN} furthest from target, of{" "}
                      {summary.offTarget.length}.{" "}
                      <Link to="/recipes" className="underline underline-offset-4">
                        See all recipes
                      </Link>
                    </p>
                  )}
                </>
              )}
            </CardContent>
          </Card>

          {/* ── Menu sections ─────────────────────────────────────────────────── */}
          <Card className="mb-6">
            <CardHeader>
              <CardTitle className="text-base">Food cost by menu section</CardTitle>
              <CardDescription>
                Each section weighted by money, worst first — one cheap side dish
                should not offset a platter.
              </CardDescription>
            </CardHeader>
            <CardContent>
              <Table>
                <TableHeader>
                  <TableRow>
                    <TableHead>Section</TableHead>
                    <TableHead className="text-right">Dishes</TableHead>
                    <TableHead className="text-right">Off target</TableHead>
                    <TableHead className="text-right">Cost</TableHead>
                    <TableHead className="text-right">Menu value</TableHead>
                    <TableHead className="text-right">Food cost</TableHead>
                  </TableRow>
                </TableHeader>
                <TableBody>
                  {summary.sections.map((s) => (
                    <TableRow key={s.category}>
                      <TableCell className="font-medium">
                        <Link
                          to={`/recipes?category=${encodeURIComponent(s.category)}`}
                          className="underline-offset-4 hover:underline"
                        >
                          {s.category}
                        </Link>
                      </TableCell>
                      <TableCell className="text-right tabular-nums">
                        {s.dishes}
                      </TableCell>
                      <TableCell className="text-right tabular-nums">
                        {s.offTarget > 0 ? (
                          <span className="text-status-warning">{s.offTarget}</span>
                        ) : (
                          <span className="text-muted-foreground">--</span>
                        )}
                      </TableCell>
                      <TableCell className="text-right">
                        <CurrencyDisplay value={s.cog.toFixed(2)} />
                      </TableCell>
                      <TableCell className="text-right">
                        <CurrencyDisplay value={s.revenue.toFixed(2)} />
                      </TableCell>
                      <TableCell className="text-right">
                        <FoodCostIndicator value={s.percent} />
                      </TableCell>
                    </TableRow>
                  ))}
                </TableBody>
              </Table>
            </CardContent>
          </Card>
      </section>
    ),
    catalogue: (
      <section>
          {/* ── Catalogue ─────────────────────────────────────────────────────── */}
          <div className="grid gap-4 sm:grid-cols-2 lg:grid-cols-3">
            {[
              {
                title: "Products",
                value: products.length,
                description: "Ingredients in your catalogue",
                icon: Package,
                href: "/products",
              },
              {
                title: "Recipes",
                value: recipes.length,
                description:
                  summary.unpriced > 0
                    ? `${summary.unpriced} without a menu price`
                    : "All priced",
                icon: ChefHat,
                href: "/recipes",
              },
              {
                title: "Sub Recipes",
                value: subRecipes.length,
                description: "Reusable preparations",
                icon: Layers,
                href: "/sub-recipes",
              },
            ].map((stat) => (
              <Card key={stat.title}>
                <CardHeader>
                  <CardDescription className="flex items-center gap-2">
                    <stat.icon className="size-4" aria-hidden="true" />
                    {stat.title}
                  </CardDescription>
                  <CardTitle className="text-3xl tabular-nums">
                    {stat.value.toLocaleString()}
                  </CardTitle>
                </CardHeader>
                <CardContent>
                  <p className="mb-3 text-xs text-muted-foreground">
                    {stat.description}
                  </p>
                  <Button
                    variant="outline"
                    size="sm"
                    nativeButton={false}
                    render={<Link to={stat.href} />}
                  >
                    View {stat.title}
                    <ArrowRight className="ml-1 size-3" aria-hidden="true" />
                  </Button>
                </CardContent>
              </Card>
            ))}
          </div>
      </section>
    ),
  };

  return (
    <div>
      <PageHeader
        title="Dashboard"
        description="Every department, today. Below it, food cost across the menu."
      />

      {/*
        * The whole venue first, then a tile per department, then the food-cost
        * screen this page has always been.
        *
        * The ordering is the argument. The original brief was that the main
        * dashboard should be "the CEO looking at the full scope of the
        * business" while the food-cost view stays as the culinary one — so the
        * culinary content is kept entirely and moved under the overview rather
        * than to another route, because it is what a head chef opens this page
        * for and a redirect would cost them a click to punish them for not
        * being the owner.
        *
        * What anybody sees in the overview is their grants, not their role.
        * See `unit_overview` in migration 0074.
        */}
      <DashboardToolbar shown={shown} source={layout?.source ?? null} onEdit={() => setEditing(true)} />
      {editing && (
        <div className="mb-6">
          <LayoutEditor
            surface="DASHBOARD" registry={DASHBOARD_TILES} current={shown}
            title="What this dashboard shows, and in what order"
            onSaved={reloadLayout} onClose={() => setEditing(false)}
          />
        </div>
      )}
      <div className="space-y-4">
        {shown.map((k) => <div key={k}>{tiles[k]}</div>)}
      </div>
    </div>
  );
}

/** One line above the tiles: whose layout this is, and the way to change it. */
function DashboardToolbar({
  shown, source, onEdit,
}: { shown: string[]; source: "PERSON" | "ROLE" | null; onEdit: () => void }) {
  const whose = source === "PERSON" ? "your layout"
    : source === "ROLE" ? "your role's default" : "the standard layout";
  return (
    <div className="mb-4 flex items-center justify-between text-xs text-muted-foreground">
      <span>
        {shown.length} of {DASHBOARD_TILES.length} sections, in {whose}.
      </span>
      <Button size="sm" variant="ghost" onClick={onEdit}>
        <LayoutGrid aria-hidden="true" />
        Customise
      </Button>
    </div>
  );
}
