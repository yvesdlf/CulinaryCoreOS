// ---------------------------------------------------------------------------
// Approval limits, and whether the venue ever chose them (0150)
// ---------------------------------------------------------------------------
// Every venue starts with the same three tiers. They are enforced from day
// one, so this card says plainly when they are still the starting values
// nobody here picked, and lets somebody with Parameters set or keep them.
// ---------------------------------------------------------------------------

import { useState } from "react";
import { TriangleAlert } from "lucide-react";
import { toast } from "sonner";

import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";
import { CurrencyDisplay } from "@/components/shared/currency-display";
import { confirmApprovalPolicies, setApprovalLimit } from "@/data/repository";
import { useCanWriteSection } from "@/stores/access-store";
import type { ApprovalPolicy } from "@/engine/purchasing";

const DOCS: { type: ApprovalPolicy["documentType"]; label: string }[] = [
  { type: "REQUISITION", label: "Requisitions" },
  { type: "PURCHASE_ORDER", label: "Purchase orders" },
];

export function ApprovalLimitsCard({
  policies, onChanged,
}: {
  policies: ApprovalPolicy[];
  onChanged: () => void | Promise<void>;
}) {
  const canWrite = useCanWriteSection("PARAMETERS");
  const [draft, setDraft] = useState<Record<string, string>>({});
  const [busy, setBusy] = useState(false);
  const placeholders = policies.filter((p) => !p.confirmedAt);

  async function run(label: string, fn: () => Promise<unknown>) {
    setBusy(true);
    try {
      await fn();
      toast.success(label);
      setDraft({});
      await onChanged();
    } catch (err) {
      toast.error("Not saved", { description: err instanceof Error ? err.message : String(err) });
    } finally {
      setBusy(false);
    }
  }

  return (
    <Card>
      <CardHeader className="pb-2">
        <CardTitle className="text-sm font-medium">Approval thresholds</CardTitle>
      </CardHeader>
      <CardContent className="space-y-3">
        {placeholders.length > 0 && (
          <div role="status" className="flex gap-2 rounded-md border border-amber-500/40 bg-amber-500/10 p-2 text-sm">
            <TriangleAlert aria-hidden="true" className="mt-0.5 size-4 shrink-0 text-amber-600" />
            <p>
              <span className="font-medium">Placeholder limits.</span>{" "}
              {placeholders.length} of {policies.length} tiers are the starting
              values every venue gets, not a figure anybody here chose. They are
              enforced anyway. Set them to your finance policy, or keep them as
              they are.
            </p>
          </div>
        )}

        {DOCS.map(({ type, label }) => {
          const tiers = policies.filter((p) => p.documentType === type)
            .sort((a, b) => Number(a.minAmount) - Number(b.minAmount));
          if (tiers.length === 0) return null;
          return (
            <div key={type} className="space-y-1">
              <p className="text-xs font-medium text-muted-foreground">{label}</p>
              {tiers.map((p) => {
                const key = `${type}:${p.minAmount}`;
                const editable = canWrite && Number(p.minAmount) > 0;
                return (
                  <div key={key} className="flex flex-wrap items-center gap-2 text-sm">
                    {editable ? (
                      <>
                        <Label htmlFor={key} className="sr-only">
                          {label}: amount from which {p.requiredRole.toLowerCase()} approval is needed
                        </Label>
                        From
                        <Input id={key} className="h-8 w-36" inputMode="decimal"
                          value={draft[key] ?? String(Number(p.minAmount))}
                          onChange={(e) => setDraft((d) => ({ ...d, [key]: e.target.value }))} />
                      </>
                    ) : (
                      <span>From <CurrencyDisplay value={p.minAmount} /></span>
                    )}
                    <span>: approver must be <span className="font-medium">{p.requiredRole.toLowerCase()}</span> or above.</span>
                    <span className="text-xs text-muted-foreground">
                      {p.confirmedAt
                        ? `Set by ${p.confirmedByEmail ?? "the venue"} on ${p.confirmedAt.slice(0, 10)}`
                        : "placeholder"}
                    </span>
                    {editable && draft[key] !== undefined && draft[key] !== String(Number(p.minAmount)) && (
                      <Button size="xs" disabled={busy || !/^\d+(\.\d+)?$/.test(draft[key])}
                        onClick={() => void run("Limit set", () => setApprovalLimit(type, p.minAmount, draft[key]))}>
                        Save
                      </Button>
                    )}
                  </div>
                );
              })}
            </div>
          );
        })}

        {canWrite && placeholders.length > 0 && (
          <Button size="sm" variant="outline" disabled={busy}
            onClick={() => void run("Kept as this venue's limits", confirmApprovalPolicies)}>
            Keep these values as ours
          </Button>
        )}
        <p className="text-xs text-muted-foreground">
          The first tier (from zero) is who may approve at all; the others are
          the amounts above which a more senior approver is needed.
        </p>
      </CardContent>
    </Card>
  );
}
