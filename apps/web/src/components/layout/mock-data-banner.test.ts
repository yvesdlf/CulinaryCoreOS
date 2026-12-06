import { describe, expect, it, vi } from "vitest";
import { createElement } from "react";
import { renderToStaticMarkup } from "react-dom/server";

/*
 * P0.3: a build without a database must say, on every screen, that its
 * figures are invented. These fail if the banner stops rendering without a
 * database, or starts rendering with one.
 */
describe("MockDataBanner", () => {
  it("speaks up when there is no database", async () => {
    vi.resetModules();
    vi.doMock("@/lib/supabase", () => ({ isSupabaseConfigured: false }));
    const { MockDataBanner } = await import("./mock-data-banner");
    const html = renderToStaticMarkup(createElement(MockDataBanner));
    expect(html).toContain('role="alert"');
    expect(html).toContain("Sample data — nothing here is saved.");
  });

  it("is silent when there is one", async () => {
    vi.resetModules();
    vi.doMock("@/lib/supabase", () => ({ isSupabaseConfigured: true }));
    const { MockDataBanner } = await import("./mock-data-banner");
    expect(renderToStaticMarkup(createElement(MockDataBanner))).toBe("");
  });
});
