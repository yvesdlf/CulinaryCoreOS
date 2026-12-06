import { test, expect } from "@playwright/test";

/**
 * The production bundle loads, under the production headers.
 *
 * Run against `scripts/serve-dist.mjs` (E2E_BASE_URL=http://localhost:4173).
 * It exists because the build once shipped a blank page — "Cannot read
 * properties of undefined (reading 'useState')" from two vendor chunks that
 * imported each other — and nothing failed: the other suites run the dev
 * server. A page error or a CSP violation fails this test.
 */
test.use({ storageState: { cookies: [], origins: [] } });

test("the production build renders the sign-in page without errors", async ({ page }) => {
  const problems: string[] = [];
  page.on("pageerror", (err) => problems.push(`page error: ${err.message}`));
  page.on("console", (msg) => {
    if (msg.type() === "error" && /Content Security Policy|Refused to/i.test(msg.text())) {
      problems.push(`csp: ${msg.text()}`);
    }
  });

  await page.goto("/");
  await expect(page.getByLabel("Email")).toBeVisible();
  expect(problems).toEqual([]);
});

/*
 * P0.9 — the first-deploy smoke test. The same file runs in CI against the
 * local production server and, by `scripts/smoke-deployed.sh <url>`, against
 * a real deployment: what a venue's browser would get, checked the same way.
 */
test("the security headers are served", async ({ request }) => {
  const res = await request.get("/");
  expect(res.status()).toBe(200);
  const h = res.headers();
  expect(h["content-security-policy"], "CSP").toBeTruthy();
  expect(h["strict-transport-security"], "HSTS").toBeTruthy();
  expect(h["x-content-type-options"]).toBe("nosniff");
});

test("a deep link is the app, not a 404", async ({ page }) => {
  const res = await page.goto("/reports?tab=labour");
  expect(res?.status()).toBe(200);
  await expect(page.getByLabel("Email")).toBeVisible();
});

test("a deployment with a database never shows the sample catalogue", async ({ page }) => {
  await page.goto("/");
  await expect(page.getByLabel("Email")).toBeVisible();
  await expect(page.getByText("Sample data — nothing here is saved.")).toHaveCount(0);
});

test("a signed-out caller reads nothing from the database", async ({ request }) => {
  const url = process.env.VITE_SUPABASE_URL;
  const key = process.env.VITE_SUPABASE_ANON_KEY;
  test.skip(!url || !key, "needs VITE_SUPABASE_URL and VITE_SUPABASE_ANON_KEY");
  for (const table of ["recipes", "products", "employees", "daily_takings"]) {
    const res = await request.get(`${url}/rest/v1/${table}?select=*&limit=1`, {
      headers: { apikey: key!, Authorization: `Bearer ${key}` },
    });
    // Refused outright, or allowed to ask and shown nothing: either way, no
    // row. A 404 is not accepted — it means the URL is wrong, not locked.
    if (res.status() === 200) expect(await res.json(), table).toEqual([]);
    else expect([401, 403], table).toContain(res.status());
  }
});
