// ---------------------------------------------------------------------------
// Invented figures (0153)
// ---------------------------------------------------------------------------
// A demo venue says so on every screen, and rows a seed invented can be
// removed in one action that cannot reach a figure a person entered.
// ---------------------------------------------------------------------------

import { isSupabaseConfigured, requireSupabase } from "@/lib/supabase";
import { currentOrgId, fail } from "./_shared";

/** Whether every figure in the signed-in venue is invented. False without a database. */
export async function fetchIsDemoVenue(): Promise<boolean> {
  if (!isSupabaseConfigured) return false;
  const db = requireSupabase();
  const { data: org } = await db.rpc("auth_default_org_id");
  if (!org) return false;
  const { data, error } = await db.from("organizations")
    .select("is_demo").eq("id", org as string).maybeSingle();
  if (error) fail("fetchIsDemoVenue", error);
  return Boolean((data as { is_demo?: boolean } | null)?.is_demo);
}

export interface SampleCount { kind: string; rows: number }

export async function fetchSampleDataCounts(): Promise<SampleCount[]> {
  const db = requireSupabase();
  const org = await currentOrgId();
  const { data, error } = await db.rpc("sample_data_counts", { p_org: org });
  if (error) fail("fetchSampleDataCounts", error);
  return ((data ?? []) as { kind: string; sample_rows: number }[])
    .map((r) => ({ kind: r.kind, rows: Number(r.sample_rows) }));
}

/** Owner only. Removes rows marked SAMPLE in this venue and nothing else. */
export async function removeSampleData(): Promise<SampleCount[]> {
  const db = requireSupabase();
  const org = await currentOrgId();
  const { data, error } = await db.rpc("remove_sample_data", { p_org: org });
  if (error) throw new Error(error.message);
  return ((data ?? []) as { kind: string; removed: number }[])
    .map((r) => ({ kind: r.kind, rows: Number(r.removed) }));
}

// ── Integrations (0154) ─────────────────────────────────────────────────────

export type IntegrationState = "NOT_CONFIGURED" | "CONFIGURED" | "FAILING" | "AWAITING_PROVIDER";

export interface IntegrationStatus {
  integration: string; area: string; state: IntegrationState;
  lastActivity: string | null; errors: number; lastError: string | null; detail: string;
}

/** Owners and admins. No secret or channel config is ever in this. */
export async function fetchIntegrationStatus(): Promise<IntegrationStatus[]> {
  const db = requireSupabase();
  const org = await currentOrgId();
  const { data, error } = await db.rpc("integration_status", { p_org: org });
  if (error) fail("fetchIntegrationStatus", error);
  return ((data ?? []) as any[]).map((r) => ({
    integration: r.integration, area: r.area, state: r.state,
    lastActivity: r.last_activity, errors: Number(r.errors ?? 0),
    lastError: r.last_error, detail: r.detail ?? "",
  }));
}
