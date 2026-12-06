// ---------------------------------------------------------------------------
// Recruitment: candidates against an approved hiring request (0149)
// ---------------------------------------------------------------------------
// Every rule lives in the database: stages in order, a reason for "not
// selected", no hire without an accepted offer, and nothing moved except by
// a signed-in person. These functions only carry the request.
// ---------------------------------------------------------------------------

import { requireSupabase } from "@/lib/supabase";
import { fail } from "./_shared";

export type CandidateStage =
  | "APPLIED" | "SCREENING" | "INTERVIEW" | "OFFER" | "HIRED" | "NOT_SELECTED" | "WITHDRAWN";

export const OPEN_STAGES: CandidateStage[] = ["APPLIED", "SCREENING", "INTERVIEW", "OFFER"];

/** The one step forward from each open stage, short of hiring. */
export const NEXT_STAGE: Partial<Record<CandidateStage, CandidateStage>> = {
  APPLIED: "SCREENING",
  SCREENING: "INTERVIEW",
  INTERVIEW: "OFFER",
};

export interface CandidateOffer {
  id: string;
  startDate: string;
  monthlySalary: number | null;
  status: "DRAFT" | "SENT" | "ACCEPTED" | "DECLINED" | "WITHDRAWN";
}

export interface CandidateInterview {
  id: string;
  scheduledAt: string;
  interviewerEmail: string | null;
  outcome: "PENDING" | "PROCEED" | "DO_NOT_PROCEED";
  notes: string | null;
}

export interface Candidate {
  id: string;
  hiringRequestId: string;
  /** Null once hired (see the staff record) or erased. */
  fullName: string | null;
  email: string | null;
  phone: string | null;
  source: string | null;
  stage: CandidateStage;
  stageChangedAt: string;
  stageChangedByEmail: string | null;
  decisionReason: string | null;
  employeeId: string | null;
  employeeName: string | null;
  retainUntil: string | null;
  erasedAt: string | null;
  interviews: CandidateInterview[];
  offers: CandidateOffer[];
}

export async function fetchCandidates(hiringRequestId: string): Promise<Candidate[]> {
  const { data, error } = await requireSupabase()
    .from("candidates")
    .select("*, employees(first_name, last_name), candidate_interviews(*), candidate_offers(*)")
    .eq("hiring_request_id", hiringRequestId)
    .order("created_at");
  if (error) fail("fetchCandidates", error);
  return (data ?? []).map((r: any) => ({
    id: r.id, hiringRequestId: r.hiring_request_id,
    fullName: r.full_name ?? null, email: r.email ?? null, phone: r.phone ?? null,
    source: r.source ?? null, stage: r.stage, stageChangedAt: r.stage_changed_at,
    stageChangedByEmail: r.stage_changed_by_email ?? null,
    decisionReason: r.decision_reason ?? null, employeeId: r.employee_id ?? null,
    employeeName: r.employees ? `${r.employees.first_name} ${r.employees.last_name}` : null,
    retainUntil: r.retain_until ?? null, erasedAt: r.erased_at ?? null,
    interviews: (r.candidate_interviews ?? [])
      .map((i: any) => ({
        id: i.id, scheduledAt: i.scheduled_at, interviewerEmail: i.interviewer_email ?? null,
        outcome: i.outcome, notes: i.notes ?? null,
      }))
      .sort((a: CandidateInterview, b: CandidateInterview) => a.scheduledAt.localeCompare(b.scheduledAt)),
    offers: (r.candidate_offers ?? []).map((o: any) => ({
      id: o.id, startDate: o.start_date,
      monthlySalary: o.monthly_salary === null ? null : Number(o.monthly_salary),
      status: o.status,
    })),
  }));
}

/** Database messages are written to be shown: pass them through whole. */
function raise(error: { message: string } | null): void {
  if (error) throw new Error(error.message);
}

export async function addCandidate(input: {
  hiringRequestId: string; fullName: string; email: string | null;
  phone: string | null; source: string | null;
}): Promise<void> {
  const { error } = await requireSupabase().from("candidates").insert({
    hiring_request_id: input.hiringRequestId, full_name: input.fullName,
    email: input.email, phone: input.phone, source: input.source,
  });
  raise(error);
}

export async function moveCandidate(
  id: string, stage: CandidateStage, reason: string | null = null,
): Promise<void> {
  const { error } = await requireSupabase().from("candidates")
    .update({ stage, decision_reason: reason }).eq("id", id);
  raise(error);
}

export async function recordInterview(input: {
  candidateId: string; scheduledAt: string;
  outcome: CandidateInterview["outcome"]; notes: string | null;
}): Promise<void> {
  const db = requireSupabase();
  const { data: auth } = await db.auth.getUser();
  const { error } = await db.from("candidate_interviews").insert({
    candidate_id: input.candidateId, scheduled_at: input.scheduledAt,
    interviewer_email: auth.user?.email ?? null, outcome: input.outcome, notes: input.notes,
  });
  raise(error);
}

export async function makeOffer(input: {
  candidateId: string; startDate: string; monthlySalary: number | null;
}): Promise<void> {
  const { error } = await requireSupabase().from("candidate_offers").insert({
    candidate_id: input.candidateId, start_date: input.startDate,
    monthly_salary: input.monthlySalary, status: "SENT",
  });
  raise(error);
}

export async function decideOffer(
  id: string, status: "ACCEPTED" | "DECLINED" | "WITHDRAWN",
): Promise<void> {
  const { error } = await requireSupabase().from("candidate_offers")
    .update({ status }).eq("id", id);
  raise(error);
}

export async function hireCandidate(id: string, employeeNumber: string): Promise<string> {
  const { data, error } = await requireSupabase()
    .rpc("hire_candidate", { p_candidate: id, p_employee_number: employeeNumber });
  raise(error);
  return data as string;
}

export async function eraseCandidate(id: string, requestRef: string): Promise<void> {
  const { error } = await requireSupabase()
    .rpc("erase_candidate", { p_candidate: id, p_request_ref: requestRef });
  raise(error);
}
