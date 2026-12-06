// ---------------------------------------------------------------------------
// What each person sees first — the registry and how a saved layout applies
// ---------------------------------------------------------------------------
// D3 and L1 of docs/SIMPHONY_DASHBOARD_PLAN.md. The database stores ordered
// keys per role and per person (0143, `screen_layouts`); this file says what
// the keys are and how a list of them becomes what the screen shows.
//
// A layout is a preference, never a permission: every tile and report reads
// views that keep their own gates. Keys the app no longer knows are skipped,
// so retiring a report never strands somebody's layout.
// ---------------------------------------------------------------------------

export type Surface = "DASHBOARD" | "REPORTS";

export interface ScreenItem {
  key: string;
  title: string;
  /** Group heading in the library. */
  category?: string;
  /** Extra words the search should match. */
  keywords?: string;
}

/** Dashboard tiles, in the app's own order. */
export const DASHBOARD_TILES: ScreenItem[] = [
  { key: "money", title: "The money (P&L against last period and last year)" },
  { key: "pace", title: "Sales against the forecast" },
  { key: "venue", title: "The venue today" },
  { key: "units", title: "A tile per department" },
  { key: "food-cost", title: "Food cost across the menu" },
  { key: "catalogue", title: "Products, recipes and preparations" },
];

/** Every report, in the library's order, grouped by category. */
export const REPORTS: ScreenItem[] = [
  { key: "trend", title: "Trend", category: "Sales", keywords: "over time months revenue" },
  { key: "sales", title: "Sales", category: "Sales", keywords: "outlet channel covers spend" },
  { key: "variance", title: "Variance", category: "Sales", keywords: "week before year before compare day" },
  { key: "weekdays", title: "Weekdays", category: "Sales", keywords: "day of week busiest" },
  { key: "posting", title: "Posted", category: "Sales", keywords: "calendar missing takings data health" },
  { key: "profit", title: "Profit", category: "Costs", keywords: "gross margin unit" },
  { key: "goods", title: "Cost of goods", category: "Costs", keywords: "cogs food beverage" },
  { key: "pour", title: "Pour cost", category: "Costs", keywords: "bar beverage liquor" },
  { key: "payables", title: "Owed", category: "Costs", keywords: "suppliers invoices payable" },
  { key: "labour", title: "Labour", category: "People", keywords: "wages hours percent" },
  { key: "payroll", title: "Payroll", category: "People", keywords: "pay run wages" },
  { key: "productivity", title: "Productivity", category: "People", keywords: "covers per hour sales per hour" },
  { key: "hr", title: "HR cases", category: "People", keywords: "grievance disciplinary" },
  { key: "hygiene", title: "Hygiene", category: "Compliance", keywords: "haccp temperature checks" },
  { key: "traceability", title: "Traceability", category: "Compliance", keywords: "lot batch recall" },
  { key: "production", title: "Production", category: "Operations", keywords: "prep batches kitchen" },
  { key: "maintenance", title: "Maintenance", category: "Operations", keywords: "work orders assets" },
  { key: "housekeeping", title: "Housekeeping", category: "Operations", keywords: "rooms inspections" },
  { key: "requests", title: "Requests", category: "Operations", keywords: "promise late" },
  { key: "handover", title: "Handover", category: "Operations", keywords: "shift notes" },
];

export const REPORT_KEYS = new Set(REPORTS.map((r) => r.key));

/**
 * The tiles to show, in order. No saved layout means the app's own order;
 * a saved one is applied as written, minus keys the app no longer knows,
 * and an empty one hides everything (somebody chose that).
 */
export function applyLayout(registry: ScreenItem[], saved: string[] | null): string[] {
  const known = new Set(registry.map((i) => i.key));
  if (saved == null) return registry.map((i) => i.key);
  const seen = new Set<string>();
  return saved.filter((k) => known.has(k) && !seen.has(k) && (seen.add(k), true));
}

/** Reports matching a search, by title, category or keyword. */
export function searchReports(query: string, reports: ScreenItem[] = REPORTS): ScreenItem[] {
  const words = query.toLowerCase().split(/\s+/).filter(Boolean);
  if (words.length === 0) return reports;
  return reports.filter((r) => {
    const hay = `${r.title} ${r.category ?? ""} ${r.keywords ?? ""}`.toLowerCase();
    return words.every((w) => hay.includes(w));
  });
}

/** Move one key up or down a list, returning a new list. */
export function moveKey(list: string[], key: string, by: -1 | 1): string[] {
  const i = list.indexOf(key);
  const j = i + by;
  if (i < 0 || j < 0 || j >= list.length) return list;
  const next = [...list];
  [next[i], next[j]] = [next[j], next[i]];
  return next;
}
