// Accounting export (0145): accounts, mappings, what is waiting, and batches.
import { requireSupabase } from "@/lib/supabase";
import { fail } from "./_shared";

export type MappingKind = "PRODUCT_CATEGORY" | "DEFAULT_EXPENSE" | "TAX" | "PAYABLE";

export interface LedgerAccount { id: string; code: string; name: string; active: boolean }
export interface AccountMapping { id: string; kind: MappingKind; sourceKey: string; accountId: string }
export interface WaitingInvoice {
  invoiceId: string; invoiceNumber: string; supplier: string | null;
  invoiceDate: string; totalAmount: number; problems: string | null;
}
export interface ExportBatch {
  id: string; createdAt: string; createdByEmail: string | null; note: string | null;
  invoiceCount: number; totalAmount: number;
  pending: number; posted: number; failed: number;
}
export interface JournalLine {
  invoiceNumber: string; invoiceDate: string; supplier: string | null; account: string | null;
  costCentre: string | null; description: string | null; debit: number; credit: number;
}

const db = () => requireSupabase();

export async function fetchAccounts(): Promise<LedgerAccount[]> {
  const { data, error } = await db().from("ledger_accounts").select("id, code, name, active").order("code");
  if (error) fail("fetchAccounts", error);
  return (data ?? []) as LedgerAccount[];
}

export async function addAccount(code: string, name: string): Promise<void> {
  const { error } = await db().from("ledger_accounts").insert({ code: code.trim(), name: name.trim() });
  if (error) fail("addAccount", error);
}

export async function fetchMappings(): Promise<AccountMapping[]> {
  const { data, error } = await db().from("account_mappings").select("id, kind, source_key, account_id");
  if (error) fail("fetchMappings", error);
  return (data ?? []).map((r) => ({
    id: r.id, kind: r.kind as MappingKind, sourceKey: r.source_key, accountId: r.account_id,
  }));
}

/** Point a kind/key at an account, or clear it with `null`. */
export async function setMapping(kind: MappingKind, sourceKey: string, accountId: string | null): Promise<void> {
  const q = db().from("account_mappings");
  const { error } = accountId
    ? await q.upsert({ kind, source_key: sourceKey, account_id: accountId },
                     { onConflict: "org_id,kind,source_key" })
    : await q.delete().eq("kind", kind).eq("source_key", sourceKey);
  if (error) fail("setMapping", error);
}

export async function fetchWaiting(): Promise<WaitingInvoice[]> {
  const { data, error } = await db().rpc("invoices_to_export");
  if (error) fail("fetchWaiting", error);
  return ((data ?? []) as Record<string, unknown>[]).map((r) => ({
    invoiceId: String(r.invoice_id), invoiceNumber: String(r.invoice_number),
    supplier: (r.supplier as string) ?? null, invoiceDate: String(r.invoice_date),
    totalAmount: Number(r.total_amount), problems: (r.problems as string) ?? null,
  }));
}

export async function createExport(invoiceIds: string[], note: string): Promise<string> {
  const { data, error } = await db().rpc("create_accounting_export", { p_invoices: invoiceIds, p_note: note });
  if (error) fail("createExport", error);
  return String(data);
}

export async function fetchExports(): Promise<ExportBatch[]> {
  const { data, error } = await db()
    .from("accounting_exports")
    .select("id, created_at, created_by_email, note, invoice_count, total_amount, accounting_export_items(posting_status)")
    .order("created_at", { ascending: false })
    .limit(50);
  if (error) fail("fetchExports", error);
  return (data ?? []).map((r) => {
    const items = (r.accounting_export_items ?? []) as { posting_status: string }[];
    const n = (s: string) => items.filter((i) => i.posting_status === s).length;
    return {
      id: r.id, createdAt: r.created_at, createdByEmail: r.created_by_email, note: r.note,
      invoiceCount: r.invoice_count, totalAmount: Number(r.total_amount),
      pending: n("PENDING"), posted: n("POSTED"), failed: n("FAILED"),
    };
  });
}

export async function fetchJournal(exportId: string): Promise<JournalLine[]> {
  const { data, error } = await db().rpc("accounting_export_journal", { p_export: exportId });
  if (error) fail("fetchJournal", error);
  return ((data ?? []) as Record<string, unknown>[]).map((r) => ({
    invoiceNumber: String(r.invoice_number), invoiceDate: String(r.invoice_date),
    supplier: (r.supplier as string) ?? null, account: (r.account as string) ?? null,
    costCentre: (r.cost_centre as string) ?? null, description: (r.description as string) ?? null,
    debit: Number(r.debit), credit: Number(r.credit),
  }));
}

export async function recordResult(exportId: string, status: "POSTED" | "FAILED", reason?: string): Promise<number> {
  const { data, error } = await db().rpc("record_export_result", {
    p_export: exportId, p_status: status, p_error: reason ?? null,
  });
  if (error) fail("recordResult", error);
  return Number(data);
}
