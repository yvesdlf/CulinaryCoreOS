/**
 * Choose and order what a screen shows — for yourself, or (with Admin) as a
 * role's default. Used by the dashboard (tiles) and the Reports page
 * ("My reports"). The database decides who may save what (0143); this only
 * offers the role option to somebody the access store says may write Admin,
 * and a refusal from the database is shown, not swallowed.
 */
import { useState } from "react";
import { ArrowDown, ArrowUp } from "lucide-react";

import { moveKey, type ScreenItem, type Surface } from "@/engine/screen-layout";
import { saveMyLayout, saveRoleLayout, resetMyLayout } from "@/data/layouts";
import type { OrgRole } from "@/stores/auth-store";
import { useSectionLevel } from "@/stores/access-store";
import { Button } from "@/components/ui/button";
import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";

const ROLES: OrgRole[] = ["OWNER", "ADMIN", "CHEF", "VIEWER"];
const roleName = (r: OrgRole) => r.charAt(0) + r.slice(1).toLowerCase();

export function LayoutEditor({
  surface, registry, current, title, onSaved, onClose,
}: {
  surface: Surface;
  registry: ScreenItem[];
  /** The keys shown now, in order. */
  current: string[];
  title: string;
  onSaved: () => void;
  onClose: () => void;
}) {
  const mayCurate = useSectionLevel("ADMIN") === "WRITE";
  const [chosen, setChosen] = useState<string[]>(current);
  const [role, setRole] = useState<OrgRole>("CHEF");
  const [busy, setBusy] = useState(false);
  const [message, setMessage] = useState<string | null>(null);

  const titleOf = (k: string) => registry.find((i) => i.key === k)?.title ?? k;
  const left = registry.filter((i) => !chosen.includes(i.key));

  const run = async (what: () => Promise<void>, done: string) => {
    setBusy(true);
    setMessage(null);
    try {
      await what();
      setMessage(done);
      onSaved();
    } catch (e) {
      setMessage(e instanceof Error ? e.message : "That could not be saved.");
    } finally {
      setBusy(false);
    }
  };

  return (
    <Card>
      <CardHeader className="pb-2">
        <CardTitle className="text-sm">{title}</CardTitle>
      </CardHeader>
      <CardContent className="space-y-3 text-sm">
        <ol className="space-y-1" aria-label="Shown, in this order">
          {chosen.map((k, i) => (
            <li key={k} className="flex items-center gap-2">
              <input
                type="checkbox" checked aria-label={`Show ${titleOf(k)}`}
                onChange={() => setChosen(chosen.filter((x) => x !== k))}
              />
              <span className="flex-1">{titleOf(k)}</span>
              <Button size="icon-sm" variant="ghost" aria-label={`Move ${titleOf(k)} up`}
                      disabled={i === 0} onClick={() => setChosen(moveKey(chosen, k, -1))}>
                <ArrowUp />
              </Button>
              <Button size="icon-sm" variant="ghost" aria-label={`Move ${titleOf(k)} down`}
                      disabled={i === chosen.length - 1} onClick={() => setChosen(moveKey(chosen, k, 1))}>
                <ArrowDown />
              </Button>
            </li>
          ))}
          {chosen.length === 0 && <li className="text-muted-foreground">Nothing chosen.</li>}
        </ol>
        {left.length > 0 && (
          <ul className="space-y-1 border-t pt-2" aria-label="Not shown">
            {left.map((i) => (
              <li key={i.key} className="flex items-center gap-2 text-muted-foreground">
                <input
                  type="checkbox" checked={false} aria-label={`Show ${i.title}`}
                  onChange={() => setChosen([...chosen, i.key])}
                />
                <span>{i.title}</span>
              </li>
            ))}
          </ul>
        )}

        <div className="flex flex-wrap items-center gap-2 border-t pt-3">
          <Button size="sm" disabled={busy}
                  onClick={() => run(() => saveMyLayout(surface, chosen), "Saved for you.")}>
            Save for me
          </Button>
          <Button size="sm" variant="ghost" disabled={busy}
                  onClick={() => run(() => resetMyLayout(surface), "Back to the default.")}>
            Use the default
          </Button>
          {mayCurate && (
            <span className="flex items-center gap-2">
              <span className="text-muted-foreground">or as the default for</span>
              <select
                aria-label="Role" className="rounded border bg-background px-2 py-1"
                value={role} onChange={(e) => setRole(e.target.value as OrgRole)}
              >
                {ROLES.map((r) => <option key={r} value={r}>{roleName(r)}</option>)}
              </select>
              <Button size="sm" variant="secondary" disabled={busy}
                      onClick={() => run(() => saveRoleLayout(surface, role, chosen),
                        `Saved as the ${roleName(role)} default.`)}>
                Save as default
              </Button>
            </span>
          )}
          <Button size="sm" variant="ghost" className="ml-auto" onClick={onClose}>Close</Button>
        </div>
        {message && <p role="status" className="text-xs text-muted-foreground">{message}</p>}
      </CardContent>
    </Card>
  );
}
