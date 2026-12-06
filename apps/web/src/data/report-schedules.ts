// ---------------------------------------------------------------------------
// Scheduled reports (0155)
// ---------------------------------------------------------------------------
// A schedule renders as the person who made it, on the timer, and keeps the
// CSV. The app lists schedules and their runs, and downloads a run.
// ---------------------------------------------------------------------------

import { requireSupabase } from "@/lib/supabase";
import { currentOrgId, fail } from "./_shared";

export type ScheduledReport = "profit" | "labour";
export type Cadence = "DAILY" | "WEEKLY" | "MONTHLY";

export const SCHEDULED_REPORTS: Record<ScheduledReport, string> = {
  profit: "Profit by outlet",
  labour: "Labour against revenue",
};

export interface ReportSchedule {
  id: string; reportKey: ScheduledReport; cadence: Cadence;
  weekday: number | null; dayOfMonth: number | null; atHour: number;
  enabled: boolean; nextRunAt: string | null; lastRunAt: string | null;
  createdByEmail: string;
}

export interface ReportRun {
  id: string; scheduleId: string; reportKey: ScheduledReport;
  periodFrom: string; periodTo: string; status: "RENDERED" | "SKIPPED";
  rowCount: number; reason: string | null; createdAt: string;
}

export async function fetchReportSchedules(): Promise<ReportSchedule[]> {
  const { data, error } = await requireSupabase().from("report_schedules")
    .select("id, report_key, cadence, weekday, day_of_month, at_hour, enabled, next_run_at, last_run_at, created_by_email")
    .order("created_at");
  if (error) fail("fetchReportSchedules", error);
  return (data ?? []).map((r: any) => ({
    id: r.id, reportKey: r.report_key, cadence: r.cadence, weekday: r.weekday,
    dayOfMonth: r.day_of_month, atHour: r.at_hour, enabled: r.enabled,
    nextRunAt: r.next_run_at, lastRunAt: r.last_run_at, createdByEmail: r.created_by_email,
  }));
}

/** The latest runs, without the CSV itself: that is fetched on download. */
export async function fetchReportRuns(limit = 20): Promise<ReportRun[]> {
  const { data, error } = await requireSupabase().from("report_runs")
    .select("id, schedule_id, report_key, period_from, period_to, status, row_count, reason, created_at")
    .order("created_at", { ascending: false }).limit(limit);
  if (error) fail("fetchReportRuns", error);
  return (data ?? []).map((r: any) => ({
    id: r.id, scheduleId: r.schedule_id, reportKey: r.report_key,
    periodFrom: r.period_from, periodTo: r.period_to, status: r.status,
    rowCount: r.row_count, reason: r.reason, createdAt: r.created_at,
  }));
}

export async function fetchReportRunCsv(id: string): Promise<string> {
  const { data, error } = await requireSupabase().from("report_runs")
    .select("csv").eq("id", id).maybeSingle();
  if (error) fail("fetchReportRunCsv", error);
  return (data as { csv?: string | null } | null)?.csv ?? "";
}

export async function addReportSchedule(s: {
  reportKey: ScheduledReport; cadence: Cadence;
  weekday: number | null; dayOfMonth: number | null; atHour: number;
}): Promise<void> {
  const org = await currentOrgId();
  const { error } = await requireSupabase().from("report_schedules").insert({
    org_id: org, report_key: s.reportKey, cadence: s.cadence,
    weekday: s.cadence === "WEEKLY" ? s.weekday : null,
    day_of_month: s.cadence === "MONTHLY" ? s.dayOfMonth : null,
    at_hour: s.atHour,
  });
  if (error) throw new Error(error.message);
}

export async function setReportScheduleEnabled(id: string, enabled: boolean): Promise<void> {
  const { error } = await requireSupabase().from("report_schedules").update({ enabled }).eq("id", id);
  if (error) throw new Error(error.message);
}

export async function deleteReportSchedule(id: string): Promise<void> {
  const { error } = await requireSupabase().from("report_schedules").delete().eq("id", id);
  if (error) throw new Error(error.message);
}
