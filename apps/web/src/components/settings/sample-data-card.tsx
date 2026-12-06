// ---------------------------------------------------------------------------
// Sample data (0153)
// ---------------------------------------------------------------------------
// How many invented rows this venue holds, and, for an owner, one action that
// removes them. The removal selects on the SAMPLE mark and the venue only, so
// nothing a person entered or a till file brought in can be reached by it.
// ---------------------------------------------------------------------------

import { useCallback, useEffect, useState } from "react";
import { FlaskConical } from "lucide-react";
import { toast } from "sonner";

import { Button } from "@/components/ui/button";
import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";
import {
  Dialog, DialogContent, DialogDescription, DialogFooter, DialogHeader, DialogTitle,
} from "@/components/ui/dialog";
import {
  fetchSampleDataCounts, removeSampleData, type SampleCount,
} from "@/data/sample-data";

export function SampleDataCard({ isOwner }: { isOwner: boolean }) {
  const [counts, setCounts] = useState<SampleCount[] | null>(null);
  const [confirming, setConfirming] = useState(false);
  const [busy, setBusy] = useState(false);

  const load = useCallback(async () => {
    try { setCounts(await fetchSampleDataCounts()); }
    catch { setCounts([]); }
  }, []);
  useEffect(() => { void load(); }, [load]);

  const total = (counts ?? []).reduce((s, c) => s + c.rows, 0);
  const summary = (counts ?? []).filter((c) => c.rows > 0)
    .map((c) => `${c.rows} ${c.kind}`).join(", ");

  async function remove() {
    setBusy(true);
    try {
      const removed = await removeSampleData();
      const n = removed.reduce((s, c) => s + c.rows, 0);
      toast.success(`Removed ${n} sample rows`);
      setConfirming(false);
      await load();
    } catch (e) {
      toast.error("Not removed", { description: e instanceof Error ? e.message : String(e) });
    } finally {
      setBusy(false);
    }
  }

  return (
    <Card>
      <CardHeader>
        <CardTitle className="flex items-center gap-2 text-base">
          <FlaskConical className="size-4" aria-hidden="true" />Sample data
        </CardTitle>
      </CardHeader>
      <CardContent className="space-y-3 text-sm">
        {counts === null ? (
          <p className="text-muted-foreground">Loading…</p>
        ) : total === 0 ? (
          <p className="text-muted-foreground">
            No sample data. Every sales period and day's takings here was entered
            or imported.
          </p>
        ) : (
          <>
            <p>
              This venue holds invented figures, marked as samples: {summary}.
              Screens built on them show a flask beside each one.
            </p>
            {isOwner ? (
              <Button variant="outline" size="sm" onClick={() => setConfirming(true)}>
                Remove sample data
              </Button>
            ) : (
              <p className="text-muted-foreground">An owner can remove them.</p>
            )}
          </>
        )}
      </CardContent>

      <Dialog open={confirming} onOpenChange={(o) => !busy && setConfirming(o)}>
        <DialogContent>
          <DialogHeader>
            <DialogTitle>Remove sample data?</DialogTitle>
            <DialogDescription>
              Deletes {summary}. Only rows marked as samples are touched: nothing
              entered by a person or imported from a till file. This cannot be undone.
            </DialogDescription>
          </DialogHeader>
          <DialogFooter>
            <Button variant="outline" disabled={busy} onClick={() => setConfirming(false)}>
              Cancel
            </Button>
            <Button variant="destructive" disabled={busy} onClick={() => void remove()}>
              Remove {total} rows
            </Button>
          </DialogFooter>
        </DialogContent>
      </Dialog>
    </Card>
  );
}
