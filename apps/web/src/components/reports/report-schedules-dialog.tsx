// ---------------------------------------------------------------------------
// Scheduled reports (0155)
// ---------------------------------------------------------------------------
// Make a report arrive on its own: daily, weekly or monthly, at an hour in the
// venue's time. Each run is rendered as the person who scheduled it, kept
// here as a CSV, and announced in the app. Email and WhatsApp delivery follow
// once those channels have their keys.
// ---------------------------------------------------------------------------

import { useCallback, useEffect, useState } from "react";
import { CalendarClock, Download, Trash2 } from "lucide-react";
import { toast } from "sonner";

import { Button } from "@/components/ui/button";
import { Label } from "@/components/ui/label";
import {
  Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle,
} from "@/components/ui/dialog";
import { downloadCsv } from "@/lib/csv";
import {
  SCHEDULED_REPORTS, addReportSchedule, deleteReportSchedule, fetchReportRunCsv,
  fetchReportRuns, fetchReportSchedules, setReportScheduleEnabled,
  type Cadence, type ReportRun, type ReportSchedule, type ScheduledReport,
} from "@/data/report-schedules";

const WEEKDAYS = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"];
const SELECT = "h-9 w-full rounded-md border bg-transparent px-3 text-sm";

function when(s: ReportSchedule): string {
  const hour = `${String(s.atHour).padStart(2, "0")}:00`;
  if (s.cadence === "DAILY") return `Every day at ${hour}, for the day before`;
  if (s.cadence === "WEEKLY") return `Every ${WEEKDAYS[s.weekday ?? 1]} at ${hour}, for the week before`;
  return `On the ${s.dayOfMonth} of each month at ${hour}, for the month before`;
}

export function ReportSchedulesButton() {
  const [open, setOpen] = useState(false);
  return (
    <>
      <Button variant="outline" size="sm" onClick={() => setOpen(true)}>
        <CalendarClock className="size-4" aria-hidden="true" />Schedules
      </Button>
      {open && <ReportSchedulesDialog onClose={() => setOpen(false)} />}
    </>
  );
}

function ReportSchedulesDialog({ onClose }: { onClose: () => void }) {
  const [schedules, setSchedules] = useState<ReportSchedule[]>([]);
  const [runs, setRuns] = useState<ReportRun[]>([]);
  const [reportKey, setReportKey] = useState<ScheduledReport>("profit");
  const [cadence, setCadence] = useState<Cadence>("WEEKLY");
  const [weekday, setWeekday] = useState(1);
  const [dayOfMonth, setDayOfMonth] = useState(1);
  const [atHour, setAtHour] = useState(7);
  const [busy, setBusy] = useState(false);

  const load = useCallback(async () => {
    try {
      const [s, r] = await Promise.all([fetchReportSchedules(), fetchReportRuns()]);
      setSchedules(s); setRuns(r);
    } catch (e) {
      toast.error(e instanceof Error ? e.message : String(e));
    }
  }, []);
  useEffect(() => { void load(); }, [load]);

  async function act(f: () => Promise<void>, done: string) {
    setBusy(true);
    try { await f(); toast.success(done); await load(); }
    catch (e) { toast.error("Not saved", { description: e instanceof Error ? e.message : String(e) }); }
    finally { setBusy(false); }
  }

  async function download(run: ReportRun) {
    try {
      const csv = await fetchReportRunCsv(run.id);
      downloadCsv(`${run.reportKey}-${run.periodFrom}-to-${run.periodTo}.csv`, csv);
    } catch (e) {
      toast.error(e instanceof Error ? e.message : String(e));
    }
  }

  return (
    <Dialog open onOpenChange={(o) => !o && onClose()}>
      <DialogContent className="max-w-2xl">
        <DialogHeader>
          <DialogTitle>Scheduled reports</DialogTitle>
          <DialogDescription>
            A scheduled report is made in the venue's time and shows what the person who
            scheduled it may see. It is kept here and announced in the app. Email and
            WhatsApp delivery start once those channels are set up.
          </DialogDescription>
        </DialogHeader>

        <section aria-labelledby="new-schedule" className="space-y-3 rounded-lg border p-3">
          <h3 id="new-schedule" className="text-sm font-medium">New schedule</h3>
          <div className="grid gap-3 sm:grid-cols-4">
            <div className="space-y-1">
              <Label htmlFor="sch-report">Report</Label>
              <select id="sch-report" className={SELECT} value={reportKey}
                onChange={(e) => setReportKey(e.target.value as ScheduledReport)}>
                {Object.entries(SCHEDULED_REPORTS).map(([k, v]) => <option key={k} value={k}>{v}</option>)}
              </select>
            </div>
            <div className="space-y-1">
              <Label htmlFor="sch-cadence">How often</Label>
              <select id="sch-cadence" className={SELECT} value={cadence}
                onChange={(e) => setCadence(e.target.value as Cadence)}>
                <option value="DAILY">Daily</option>
                <option value="WEEKLY">Weekly</option>
                <option value="MONTHLY">Monthly</option>
              </select>
            </div>
            {cadence === "WEEKLY" && (
              <div className="space-y-1">
                <Label htmlFor="sch-weekday">On</Label>
                <select id="sch-weekday" className={SELECT} value={weekday}
                  onChange={(e) => setWeekday(Number(e.target.value))}>
                  {WEEKDAYS.map((d, i) => <option key={d} value={i}>{d}</option>)}
                </select>
              </div>
            )}
            {cadence === "MONTHLY" && (
              <div className="space-y-1">
                <Label htmlFor="sch-dom">Day of month</Label>
                <select id="sch-dom" className={SELECT} value={dayOfMonth}
                  onChange={(e) => setDayOfMonth(Number(e.target.value))}>
                  {Array.from({ length: 28 }, (_, i) => i + 1).map((d) => <option key={d} value={d}>{d}</option>)}
                </select>
              </div>
            )}
            <div className="space-y-1">
              <Label htmlFor="sch-hour">At</Label>
              <select id="sch-hour" className={SELECT} value={atHour}
                onChange={(e) => setAtHour(Number(e.target.value))}>
                {Array.from({ length: 24 }, (_, h) => h).map((h) => (
                  <option key={h} value={h}>{String(h).padStart(2, "0")}:00</option>
                ))}
              </select>
            </div>
          </div>
          <Button size="sm" disabled={busy} onClick={() => void act(
            () => addReportSchedule({ reportKey, cadence, weekday, dayOfMonth, atHour }),
            "Scheduled")}>
            Add schedule
          </Button>
        </section>

        <section aria-labelledby="schedules" className="space-y-2">
          <h3 id="schedules" className="text-sm font-medium">Schedules</h3>
          {schedules.length === 0 ? (
            <p className="text-sm text-muted-foreground">None yet.</p>
          ) : (
            <ul className="divide-y rounded-lg border text-sm">
              {schedules.map((s) => (
                <li key={s.id} className="flex flex-wrap items-center justify-between gap-2 p-3">
                  <div>
                    <div className="font-medium">{SCHEDULED_REPORTS[s.reportKey]}</div>
                    <div className="text-xs text-muted-foreground">
                      {when(s)} · by {s.createdByEmail} ·{" "}
                      {s.enabled && s.nextRunAt
                        ? `next ${new Date(s.nextRunAt).toLocaleString()}`
                        : "switched off"}
                    </div>
                  </div>
                  <div className="flex gap-2">
                    <Button size="sm" variant="outline" disabled={busy}
                      onClick={() => void act(() => setReportScheduleEnabled(s.id, !s.enabled),
                        s.enabled ? "Switched off" : "Switched on")}>
                      {s.enabled ? "Switch off" : "Switch on"}
                    </Button>
                    <Button size="sm" variant="outline" disabled={busy}
                      aria-label={`Delete the ${SCHEDULED_REPORTS[s.reportKey]} schedule`}
                      onClick={() => void act(() => deleteReportSchedule(s.id), "Deleted")}>
                      <Trash2 className="size-4" aria-hidden="true" />
                    </Button>
                  </div>
                </li>
              ))}
            </ul>
          )}
        </section>

        <section aria-labelledby="runs" className="space-y-2">
          <h3 id="runs" className="text-sm font-medium">Recent runs</h3>
          {runs.length === 0 ? (
            <p className="text-sm text-muted-foreground">Nothing has run yet.</p>
          ) : (
            <ul className="divide-y rounded-lg border text-sm">
              {runs.map((r) => (
                <li key={r.id} className="flex flex-wrap items-center justify-between gap-2 p-3">
                  <div>
                    <div className="font-medium">
                      {SCHEDULED_REPORTS[r.reportKey]}, {r.periodFrom} to {r.periodTo}
                    </div>
                    <div className="text-xs text-muted-foreground">
                      {new Date(r.createdAt).toLocaleString()} ·{" "}
                      {r.status === "RENDERED" ? `${r.rowCount} outlets` : `skipped: ${r.reason}`}
                    </div>
                  </div>
                  {r.status === "RENDERED" && (
                    <Button size="sm" variant="outline"
                      aria-label={`Download ${SCHEDULED_REPORTS[r.reportKey]}, ${r.periodFrom} to ${r.periodTo}`}
                      onClick={() => void download(r)}>
                      <Download className="size-4" aria-hidden="true" />CSV
                    </Button>
                  )}
                </li>
              ))}
            </ul>
          )}
        </section>
      </DialogContent>
    </Dialog>
  );
}
