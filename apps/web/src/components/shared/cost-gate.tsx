import type { ReactNode } from "react";
import { Lock } from "lucide-react";
import { useCanReadSection, useCanWriteSection } from "@/stores/access-store";

/**
 * What the signed-in person may see of money in the catalogue.
 *
 * Costs (COSTS) and supplier prices (SUPPLIER_PRICES) are their own sections
 * since migration 0156. A cook is a VIEWER without either: they read the
 * recipes, the method and the prep, and not what any of it costs.
 *
 * Like PermissionGate this is an honesty affordance. The database is the
 * control: without the section the gated views (0157) return no figures at
 * all, so a hidden column hides nothing the browser holds.
 */
export function useCostAccess() {
  return {
    seeCosts: useCanReadSection("COSTS"),
    editCosts: useCanWriteSection("COSTS"),
    seeSupplierPrices: useCanReadSection("SUPPLIER_PRICES"),
  };
}

const REASONS = {
  COSTS: "Costs are not part of your access. Ask an owner or admin if you need them.",
  SUPPLIER_PRICES:
    "Supplier prices are not part of your access. Ask an owner or admin if you need them.",
} as const;

/**
 * The permission-denied state where a cost panel or page would be.
 *
 * Shown rather than nothing (Design Bible §5, §8): a panel that silently
 * disappears reads as a bug, and the person should know who to ask.
 */
export function CostsHidden({
  section = "COSTS",
  title,
  compact = false,
}: {
  section?: keyof typeof REASONS;
  title?: string;
  compact?: boolean;
}) {
  const heading =
    title ?? (section === "COSTS" ? "Costs are hidden" : "Supplier prices are hidden");
  if (compact) {
    return (
      <span
        data-testid="costs-hidden"
        className="inline-flex items-center gap-1.5 text-sm text-muted-foreground"
        title={REASONS[section]}
      >
        <Lock aria-hidden="true" className="size-3.5" />
        {heading}
      </span>
    );
  }
  return (
    <div
      data-testid="costs-hidden"
      className="flex items-start gap-3 rounded-lg border border-dashed border-border p-4 text-sm"
    >
      <Lock aria-hidden="true" className="mt-0.5 size-4 shrink-0 text-muted-foreground" />
      <div>
        <p className="font-medium text-foreground">{heading}</p>
        <p className="text-muted-foreground">{REASONS[section]}</p>
      </div>
    </div>
  );
}

/** Renders `children` for those who may see the figures, the denied state otherwise. */
export function CostGate({
  section = "COSTS",
  children,
  fallback,
}: {
  section?: keyof typeof REASONS;
  children: ReactNode;
  /** What to show instead. Defaults to the full denied panel; pass null to show nothing. */
  fallback?: ReactNode;
}) {
  const costs = useCanReadSection("COSTS");
  const prices = useCanReadSection("SUPPLIER_PRICES");
  const allowed = section === "COSTS" ? costs : prices;
  if (allowed) return <>{children}</>;
  return <>{fallback === undefined ? <CostsHidden section={section} /> : fallback}</>;
}
