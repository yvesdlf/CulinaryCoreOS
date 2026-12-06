import { test, expect, type Page } from "@playwright/test";
import { ready, openFirstRow } from "./helpers";

/**
 * Keyboard operability — Design Bible §12.
 *
 * "Full keyboard operation, logical focus order, visible focus indicator, and
 * no keyboard trap." These are the checks a manual pass would perform, written
 * down so they run every time rather than once.
 *
 * What this does NOT cover: how VoiceOver actually speaks the page. That needs
 * a human with audio. The accessibility-tree suite is the closest proxy.
 */

/** Describe whatever currently has focus, the way a tester would note it. */
async function focused(page: Page) {
  return page.evaluate(() => {
    const el = document.activeElement as HTMLElement | null;
    if (!el || el === document.body) return { tag: "BODY", name: "", visible: false };
    const name =
      el.getAttribute("aria-label") ||
      (el.textContent || "").trim().slice(0, 40) ||
      el.getAttribute("placeholder") ||
      "";
    const s = getComputedStyle(el);
    // A focus ring may come from outline or box-shadow depending on the token.
    const visible =
      (s.outlineStyle !== "none" && parseFloat(s.outlineWidth) > 0) ||
      s.boxShadow !== "none";
    return { tag: el.tagName, role: el.getAttribute("role") || "", name, visible };
  });
}

async function tabTo(page: Page, times: number) {
  for (let i = 0; i < times; i++) await page.keyboard.press("Tab");
}

test.describe("keyboard operability", () => {
  test("every stop on the recipes page is reachable and shows focus", async ({
    page,
  }) => {
    await page.goto("/recipes");
    await ready(page, "Recipes");
    await page.locator("body").click({ position: { x: 2, y: 2 } });

    const stops: Awaited<ReturnType<typeof focused>>[] = [];
    for (let i = 0; i < 25; i++) {
      await page.keyboard.press("Tab");
      const f = await focused(page);
      if (f.tag === "BODY") break;
      stops.push(f);
    }

    // Something must be reachable at all.
    expect(stops.length).toBeGreaterThan(5);

    // Every interactive stop must show a focus indicator (§12).
    const invisible = stops.filter((s) => !s.visible);
    expect(
      invisible,
      `stops without a visible focus indicator: ${JSON.stringify(invisible)}`,
    ).toEqual([]);

    // Nothing focusable may be nameless — a screen reader would announce
    // "button" with no indication of what it does.
    const nameless = stops.filter((s) => !s.name && s.tag !== "INPUT");
    expect(
      nameless,
      `focusable elements with no accessible name: ${JSON.stringify(nameless)}`,
    ).toEqual([]);
  });

  test("command palette opens, navigates and returns focus", async ({ page }) => {
    await page.goto("/recipes");
    await ready(page, "Recipes");

    const trigger = page.getByRole("button", { name: /Search/i }).first();
    await trigger.focus();
    await page.keyboard.press("ControlOrMeta+k");

    const dialog = page.getByRole("dialog");
    await expect(dialog).toBeVisible();

    // Arrow keys must move through results without the mouse.
    await page.keyboard.press("ArrowDown");
    await page.keyboard.press("ArrowUp");

    // Escape must close it (§7 Dialog).
    await page.keyboard.press("Escape");
    await expect(dialog).toBeHidden();

    // And focus must come back to the control that opened it, not to body.
    const after = await focused(page);
    expect(after.tag).not.toBe("BODY");
  });

  test("ingredient autocomplete is fully keyboard operable", async ({ page }) => {
    await page.goto("/recipes");
    await ready(page, "Recipes");
    await openFirstRow(page);

    const add = page.getByRole("button", { name: /Add ingredient/i });
    /*
     * Reached by keyboard, not by `.focus()` alone.
     *
     * The ring is `focus-visible`, which is the right rule — a mouse click
     * should not light a button up. Chromium applies `:focus-visible` to a
     * programmatically focused form control, which is why the select test
     * below gets away with it, but not to a plain button: focus has to have
     * arrived from the keyboard. So this stepped off and back on, and the
     * assertion is now about the button's styling rather than about how
     * Playwright moved the caret.
     */
    await add.focus();
    await page.keyboard.press("Shift+Tab");
    await page.keyboard.press("Tab");
    await expect(add).toBeFocused();
    expect((await focused(page)).visible).toBe(true);

    await page.keyboard.press("Enter");
    const search = page.getByPlaceholder(/Search products/i);
    await expect(search).toBeVisible();

    await page.keyboard.press("Escape");
    await expect(search).toBeHidden();
    const after = await focused(page);
    expect(after.tag).not.toBe("BODY");
  });

  test("no keyboard trap in the recipe editor", async ({ page }) => {
    await page.goto("/recipes");
    await ready(page, "Recipes");
    await openFirstRow(page);

    // Tab well past the number of controls; if focus is trapped, the same
    // element keeps coming back and the set of names stays tiny.
    const seen = new Set<string>();
    for (let i = 0; i < 45; i++) {
      await page.keyboard.press("Tab");
      const f = await focused(page);
      seen.add(`${f.tag}:${f.role}:${f.name}`);
    }
    expect(seen.size, "focus appears trapped in a small cycle").toBeGreaterThan(8);
  });

  test("vertical tabs answer to up and down, not left and right", async ({ page }) => {
    /*
     * The People page is the only vertical tablist, and it found a defect the
     * axe sweep cannot see: `orientation` was styled but never forwarded to
     * the tabs primitive, so Arrow Down did nothing and Arrow Right moved
     * between tabs. Automated scanning does not press keys.
     */
    await page.goto("/human-resources");
    await page.getByRole("tab").first().waitFor();

    await page.getByRole("tab").first().focus();
    await page.keyboard.press("ArrowDown");
    await expect(
      page.locator(":focus")
    ).toHaveAttribute("role", "tab");
    const after = await page.evaluate(
      () => document.activeElement?.textContent?.trim() ?? "");
    expect(after).toContain("Joining");

    await page.keyboard.press("ArrowUp");
    const back = await page.evaluate(
      () => document.activeElement?.textContent?.trim() ?? "");
    expect(back).toContain("Team");
  });

  test("a select is operable without a mouse", async ({ page }) => {
    await page.goto("/recipes");
    await ready(page, "Recipes");

    const category = page.getByRole("combobox", { name: /Filter by category/i });
    await category.focus();
    expect((await focused(page)).visible).toBe(true);

    await page.keyboard.press("Enter");
    await expect(page.getByRole("listbox")).toBeVisible();
    await page.keyboard.press("Escape");
    await expect(page.getByRole("listbox")).toBeHidden();
  });

  test("sign-in can be completed with the keyboard alone", async ({
    page,
    context,
  }) => {
    await context.clearCookies();
    await page.goto("/");
    await page.evaluate(() => localStorage.clear());
    await page.reload();
    await expect(page.getByLabel("Email")).toBeVisible({ timeout: 15_000 });

    await page.locator("body").click({ position: { x: 2, y: 2 } });
    await tabTo(page, 1);
    await page.keyboard.type("demo@culinarycore.local");
    await tabTo(page, 1);
    await page.keyboard.type("demo-password-123");
    await page.keyboard.press("Enter"); // submit without reaching for the button

    await expect(
      page.getByRole("link", { name: "Recipes", exact: true }),
    ).toBeVisible({ timeout: 15_000 });
  });
});

test.describe("dashboard drill-through", () => {
  test("a line of the money card opens its report over the same period", async ({ page }) => {
    await page.goto("/");
    await ready(page, "Dashboard");

    // The card's own period, as it states it under the picker.
    const stated = await page.getByText(/\d{4}-\d{2}-\d{2} to \d{4}-\d{2}-\d{2}/).first().textContent();
    const [, from, to] = /(\d{4}-\d{2}-\d{2}) to (\d{4}-\d{2}-\d{2})/.exec(stated ?? "") ?? [];
    expect(from, "the money card states its period").toBeTruthy();

    const line = page.getByRole("link", { name: "Labour cost" });
    await line.focus();
    await page.keyboard.press("Enter");

    await expect(page).toHaveURL(new RegExp(`/reports\\?tab=labour&from=${from}&to=${to}$`));
    await expect(page.getByRole("tab", { name: "Labour", exact: true })).toHaveAttribute("aria-selected", "true");
    await expect(page.locator("#period-from")).toHaveValue(from);
    await expect(page.locator("#period-to")).toHaveValue(to);
  });

  test("a link to an unknown tab or a bad period falls back, not over", async ({ page }) => {
    await page.goto("/reports?tab=nonsense&from=2024-02-30x&to=2024-01-01");
    await expect(page.getByRole("tab", { name: "Trend", exact: true })).toHaveAttribute("aria-selected", "true");
    await expect(page.locator("#period-from")).toHaveCount(0);
  });
});

test.describe("what each person sees first", () => {
  test("a dashboard section can be hidden for yourself and brought back", async ({ page }) => {
    await page.goto("/");
    await ready(page, "Dashboard");
    await expect(page.getByText("Ingredients in your catalogue")).toBeVisible();

    try {
      await page.getByRole("button", { name: "Customise" }).click();
      await page.getByRole("checkbox", { name: "Show Products, recipes and preparations" }).uncheck();
      await page.getByRole("button", { name: "Save for me" }).click();
      await expect(page.getByRole("status")).toHaveText("Saved for you.");

      await page.reload();
      await ready(page, "Dashboard");
      await expect(page.getByText(/sections, in your layout/)).toBeVisible();
      await expect(page.getByText("Ingredients in your catalogue")).toHaveCount(0);
    } finally {
      await page.goto("/");
      await ready(page, "Dashboard");
      await page.getByRole("button", { name: "Customise" }).click();
      await page.getByRole("button", { name: "Use the default" }).click();
      await expect(page.getByRole("status")).toHaveText("Back to the default.");
    }
    await page.reload();
    await ready(page, "Dashboard");
    await expect(page.getByText("Ingredients in your catalogue")).toBeVisible();
  });

  test("the report library finds, pins and narrows", async ({ page }) => {
    await page.goto("/reports");
    await ready(page, "Reports");

    await page.getByRole("searchbox", { name: "Find a report" }).fill("busiest");
    await expect(page.getByRole("tab")).toHaveCount(1);
    await expect(page.getByRole("tab", { name: "Weekdays" })).toBeVisible();
    await page.getByRole("searchbox", { name: "Find a report" }).fill("");

    await page.getByRole("button", { name: "All reports" }).click();
    const library = page.getByRole("navigation", { name: "All reports" });
    await expect(library.getByRole("heading", { name: "Compliance" })).toBeVisible();
    await library.getByRole("button", { name: "Owed" }).click();
    await expect(page.getByRole("tab", { name: "Owed" })).toHaveAttribute("aria-selected", "true");

    try {
      await page.getByRole("button", { name: "Pin to My reports" }).click();
      await expect(page.getByRole("button", { name: "Unpin from My reports" })).toBeVisible();
      await page.reload();
      await ready(page, "Reports");
      // Pinned: the pins and the open report, not all twenty.
      await expect(page.getByRole("tab", { name: "Owed" })).toBeVisible();
      await expect(page.getByRole("tab")).toHaveCount(2); // Owed + Trend (open)
    } finally {
      await page.getByRole("tab", { name: "Owed" }).click();
      await page.getByRole("button", { name: "Unpin from My reports" }).click();
      await expect(page.getByRole("button", { name: "Pin to My reports" })).toBeVisible();
    }
    await expect(page.getByRole("tab", { name: "Hygiene" })).toBeVisible();
  });
});

test.describe("accounting export", () => {
  test("accounts are added and creditors mapped, and it survives a reload", async ({ page }) => {
    const code = `E2E${Date.now() % 100000}`;
    await page.goto("/purchasing");
    await page.getByRole("tab", { name: "Accounting" }).click();
    await expect(page.getByText("No approved invoice is waiting.")).toBeVisible({ timeout: 15_000 });

    await page.getByRole("textbox", { name: "Account code" }).fill(code);
    await page.getByRole("textbox", { name: "Account name" }).fill("Trade creditors (e2e)");
    await page.getByRole("button", { name: "Add account" }).click();
    await expect(page.getByText(`${code} · Trade creditors (e2e)`).first()).toBeVisible();

    const creditors = page.getByRole("combobox", { name: "Account for Creditors (what we owe)" });
    await creditors.selectOption({ label: `${code} · Trade creditors (e2e)` });
    await expect(page.getByText("Saved.")).toBeVisible();

    await page.reload();
    await page.getByRole("tab", { name: "Accounting" }).click();
    await expect(page.getByRole("combobox", { name: "Account for Creditors (what we owe)" }))
      .toHaveValue(/.+/);
  });
});

test.describe("takings file import", () => {
  test("a file with a bad line is refused line by line, and one missing a column is not sent", async ({ page }) => {
    await page.goto("/purchasing");
    await page.getByRole("tab", { name: "Takings" }).click();
    await page.getByRole("button", { name: "Import a file" }).click();
    const picker = page.getByLabel("Takings file");

    await picker.setInputFiles({
      name: "no-gross.csv", mimeType: "text/csv",
      buffer: Buffer.from("date,outlet,channel\n2024-04-01,X,Y\n"),
    });
    await expect(page.getByRole("alert")).toContainText('the file has no "gross" column');
    await expect(page.getByRole("button", { name: /^Import \d+ line/ })).toHaveCount(0);

    await picker.setInputFiles({
      name: "e2e-refused.csv", mimeType: "text/csv",
      buffer: Buffer.from(`date,outlet,channel,gross\n2024-04-31,NO-SUCH-OUTLET,NO-SUCH-CHANNEL,1o0\n`),
    });
    await page.getByRole("button", { name: "Import 1 line" }).click();
    const refusal = page.getByRole("alert");
    await expect(refusal).toContainText("Nothing was imported");
    await expect(refusal).toContainText('row 1: "2024-04-31" is not a date');
    await expect(refusal).toContainText('row 1: no outlet with code "NO-SUCH-OUTLET"');
    await expect(refusal).toContainText('row 1: gross "1o0" is not a number');
  });
});
