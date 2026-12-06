import { test, expect } from "@playwright/test";
import { ready, setTheme, openFirstRow } from "./helpers";

/**
 * Visual regression — Design Bible §15.
 *
 * Every screen is shot in light and dark, because the token work means a
 * regression is far more likely to appear in one theme than both. The suite
 * guards the surfaces where a silent visual break would be costly: the costing
 * panels and the allergen badges.
 *
 * List screenshots mask the table body. The baselines were previously pixel
 * bound to whatever rows the database happened to hold, so importing the real
 * catalogue reddened eleven of them at once and repairing a unit price reddened
 * them again — a suite that cries every time the seed moves is a suite people
 * stop reading. Masking keeps what these shots are actually for (layout,
 * spacing, chrome, both themes) and drops what they were never testing.
 *
 * Row rendering is not left unguarded: the allergen badge and cost summary
 * shots below are deliberately unmasked, and the a11y and screen-reader suites
 * assert on the real content.
 *
 * Today's date is masked for the same reason, and it was a worse one: the
 * header carries it on every screen, so each baseline could only match on the
 * day it was taken. A suite that goes red at midnight is one nobody can keep
 * green, and the evidence that nobody was is that it had been red for a while.
 *
 * The baselines are taken from the database `supabase/seed_local_demo.sh`
 * builds, which exists because they used to be taken from whatever state the
 * machine happened to be in. A snapshot test whose fixture cannot be rebuilt
 * is not a test.
 */

/** Everything in a shot that changes without the code changing. */
function drifting(page: import("@playwright/test").Page) {
  // "last handover <date>" on the unit tiles is the seed's real today, which
  // the frozen browser clock does not reach.
  return [page.locator("tbody"), page.getByTestId("todays-date"), page.getByTestId("drifting-date")];
}

/*
 * The browser's clock is held still. The dashboard leads with the money over
 * a period it works out from today in the browser — the month in its title,
 * the dates under it, and notes that come and go with the calendar ("not
 * finished", "contains 9 weekend days and the year before 10"). Those notes
 * change the height of the page, which no mask can absorb, so a baseline
 * would match only in the month it was taken.
 *
 * Held on a day before any demo data, so the period it reads is always the
 * same empty one. Data the server dates by its own clock is unaffected; the
 * demo seed lays that out relative to the day it is built, so it renders the
 * same whichever day that is.
 */
const FROZEN_NOW = new Date("2024-06-15T10:00:00+08:00");

test.beforeEach(async ({ page }) => {
  await page.clock.setFixedTime(FROZEN_NOW);
});

const SCREENS = [
  { name: "recipes-list", path: "/recipes", heading: "Recipes" },
  { name: "sub-recipes-list", path: "/sub-recipes", heading: "Sub Recipes" },
  { name: "products-list", path: "/products", heading: "Products" },
  { name: "allergen-matrix", path: "/allergen-matrix", heading: "Allergen matrix" },
  { name: "dashboard", path: "/", heading: "Dashboard" },
];

for (const screen of SCREENS) {
  for (const theme of ["light", "dark"] as const) {
    test(`${screen.name} — ${theme}`, async ({ page }) => {
      await page.goto(screen.path);
      await ready(page, screen.heading);
      await setTheme(page, theme);
      await expect(page).toHaveScreenshot(`${screen.name}-${theme}.png`, {
        fullPage: true,
        mask: drifting(page),
      });
    });
  }
}

test.describe("editors", () => {
  test("recipe editor — light", async ({ page }) => {
    await page.goto("/recipes");
    await ready(page, "Recipes");
    await openFirstRow(page);
    await expect(page.getByText("Cost Summary")).toBeVisible();
    await expect(page).toHaveScreenshot("recipe-editor-light.png", {
      fullPage: true,
      // The header rides along on a full-page shot, date and all.
      mask: drifting(page),
    });
  });

  test("recipe editor — dark", async ({ page }) => {
    await page.goto("/recipes");
    await ready(page, "Recipes");
    await openFirstRow(page);
    await expect(page.getByText("Cost Summary")).toBeVisible();
    await setTheme(page, "dark");
    await expect(page).toHaveScreenshot("recipe-editor-dark.png", {
      fullPage: true,
      // The header rides along on a full-page shot, date and all.
      mask: drifting(page),
    });
  });

  test("sub-recipe editor — light", async ({ page }) => {
    await page.goto("/sub-recipes");
    await ready(page, "Sub Recipes");
    await openFirstRow(page);
    await expect(page.getByText("Batch Cost")).toBeVisible();
    await expect(page).toHaveScreenshot("sub-recipe-editor-light.png", {
      fullPage: true,
      // The header rides along on a full-page shot, date and all.
      mask: drifting(page),
    });
  });
});

test.describe("components in isolation", () => {
  /**
   * The allergen row and cost summary are shot on their own so a change to
   * either is attributable, rather than hiding inside a full-page diff.
   */
  test("allergen badges", async ({ page }) => {
    await page.goto("/recipes");
    await ready(page, "Recipes");
    const cell = page.locator("tbody tr").first().locator("td").nth(3);
    await expect(cell).toHaveScreenshot("allergen-badges.png");
  });

  test("cost summary panel", async ({ page }) => {
    await page.goto("/recipes");
    await ready(page, "Recipes");
    await openFirstRow(page);
    const panel = page
      .locator('[data-slot="card"]')
      .filter({ hasText: "Cost Summary" });
    await expect(panel).toHaveScreenshot("cost-summary.png");
  });

  test("focus ring is visible on the primary action", async ({ page }) => {
    // §12 requires a visible focus indicator; a token change could remove it
    // without any other screen looking different.
    await page.goto("/recipes");
    await ready(page, "Recipes");
    // Base UI renders this as an <a> exposed with role="button", so it is
    // matched by role button rather than link.
    const create = page.getByRole("button", { name: /New Recipe/i });
    await create.focus();
    await expect(create).toHaveScreenshot("focus-primary-action.png");
  });
});
