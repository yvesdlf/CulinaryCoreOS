import { describe, expect, it } from "vitest";
import { DASHBOARD_TILES, REPORTS, applyLayout, moveKey, searchReports } from "./screen-layout";

describe("applyLayout", () => {
  it("uses the app's own order when nothing is saved", () => {
    expect(applyLayout(DASHBOARD_TILES, null)).toEqual(DASHBOARD_TILES.map((t) => t.key));
  });
  it("applies a saved order as written", () => {
    expect(applyLayout(DASHBOARD_TILES, ["units", "money"])).toEqual(["units", "money"]);
  });
  it("skips keys the app no longer knows, and duplicates", () => {
    expect(applyLayout(DASHBOARD_TILES, ["retired", "pace", "pace", "money"])).toEqual(["pace", "money"]);
  });
  it("treats an empty saved layout as a choice to hide everything", () => {
    expect(applyLayout(DASHBOARD_TILES, [])).toEqual([]);
  });
});

describe("searchReports", () => {
  it("returns everything for an empty query", () => {
    expect(searchReports("  ")).toHaveLength(REPORTS.length);
  });
  it("matches title, category and keywords, every word", () => {
    expect(searchReports("busiest").map((r) => r.key)).toEqual(["weekdays"]);
    expect(searchReports("people pay").map((r) => r.key)).toEqual(["payroll"]);
    expect(searchReports("Compliance").map((r) => r.key)).toEqual(["hygiene", "traceability"]);
  });
});

describe("moveKey", () => {
  it("swaps with the neighbour", () => {
    expect(moveKey(["a", "b", "c"], "b", -1)).toEqual(["b", "a", "c"]);
    expect(moveKey(["a", "b", "c"], "b", 1)).toEqual(["a", "c", "b"]);
  });
  it("leaves the ends and unknown keys alone", () => {
    expect(moveKey(["a", "b"], "a", -1)).toEqual(["a", "b"]);
    expect(moveKey(["a", "b"], "b", 1)).toEqual(["a", "b"]);
    expect(moveKey(["a", "b"], "z", 1)).toEqual(["a", "b"]);
  });
  it("registry keys fit the database's shape rule", () => {
    for (const k of [...DASHBOARD_TILES, ...REPORTS].map((i) => i.key)) {
      expect(k).toMatch(/^[a-z][a-z0-9-]{0,39}$/);
    }
  });
});
