// ---------------------------------------------------------------------------
// Accounting — accounts, where each line posts, and export batches (0145)
// ---------------------------------------------------------------------------
// P1.3 and P1.4 of docs/IMPLEMENTATION_CHECKLIST.md. CCOS exports to the
// venue's accounting package and keeps no ledger (docs/DECISIONS.md). Three
// parts, in the order a person needs them:
//
//   1. Accounts and where lines post: the venue's codes, then a mapping for
//      creditors, a default, each tax rate and each product category.
//   2. Waiting to export: approved invoices not yet in a batch, each saying in
//      words what stops it. Only ready ones can be ticked.
//   3. Batches: the journal each stands for, a CSV of it, and what came back
//      (posted, or failed with a reason, which frees it for another batch).
//
// The database refuses anything this screen gets wrong: an unmapped line, an
// invoice exported twice, a failure with no reason. The screen only makes the
// refusals rarer and shows them when they happen.
// ---------------------------------------------------------------------------

import { useCallback, useEffect, useMemo, useState } from "react";
import { toast } from "sonner";

import {
  addAccount, createExport, fetchAccounts, fetchExports, fetchJournal, fetchMappings,
  fetchWaiting, recordResult, setMapping,
  type AccountMapping, type ExportBatch, type JournalLine, type LedgerAccount,
  type MappingKind, type WaitingInvoice,
} from "@/data/accounting";
import { downloadCsv, toCsv } from "@/lib/csv";
import { CurrencyDisplay } from "@/components/shared/currency-display";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";
import {
  Table, TableBody, TableCell, TableHead, TableHeader, TableRow,
} from "@/components/ui/table";

export function AccountingTab({ categories, canWrite }: { categories: string[]; canWrite: boolean }) {
  const [accounts, setAccounts] = useState<LedgerAccount[]>([]);
  const [mappings, setMappings] = useState<AccountMapping[]>([]);
  const [waiting, setWaiting] = useState<WaitingInvoice[]>([]);
  const [batches, setBatches] = useState<ExportBatch[]>([]);
  const [error, setError] = useState<string | null>(null);

  const load = useCallback(async () => {
    try {
      const [a, m, w, b] = await Promise.all([fetchAccounts(), fetchMappings(), fetchWaiting(), fetchExports()]);
      setAccounts(a); setMappings(m); setWaiting(w); setBatches(b); setError(null);
    } catch (e) {
      setError(e instanceof Error ? e.message : "The accounting data could not be read.");
    }
  }, []);
  useEffect(() => { void load(); }, [load]);

  const act = async (what: () => Promise<unknown>, done: string) => {
    try { await what(); toast.success(done); await load(); }
    catch (e) { toast.error(e instanceof Error ? e.message : "That was refused."); }
  };

  if (error) return <p role="alert" className="text-sm text-destructive">{error}</p>;

  return (
    <div className="space-y-6">
      <AccountsCard accounts={accounts} mappings={mappings} categories={categories}
                    canWrite={canWrite} act={act} />
      <WaitingCard waiting={waiting} canWrite={canWrite} act={act} />
      <BatchesCard batches={batches} canWrite={canWrite} act={act} />
    </div>
  );
}

type Act = (what: () => Promise<unknown>, done: string) => Promise<void>;

function AccountsCard({ accounts, mappings, categories, canWrite, act }: {
  accounts: LedgerAccount[]; mappings: AccountMapping[]; categories: string[];
  canWrite: boolean; act: Act;
}) {
  const [code, setCode] = useState("");
  const [name, setName] = useState("");
  const [rate, setRate] = useState("");
  const mapped = (kind: MappingKind, key: string) =>
    mappings.find((m) => m.kind === kind && m.sourceKey === key)?.accountId ?? "";
  const taxKeys = useMemo(() => {
    const keys = mappings.filter((m) => m.kind === "TAX").map((m) => m.sourceKey);
    return [...new Set(keys)].sort((a, b) => Number(a) - Number(b));
  }, [mappings]);

  const rows: { kind: MappingKind; key: string; label: string }[] = [
    { kind: "PAYABLE", key: "", label: "Creditors (what we owe)" },
    { kind: "DEFAULT_EXPENSE", key: "", label: "Any line without its own account" },
    ...taxKeys.map((k) => ({ kind: "TAX" as const, key: k, label: `Tax at ${k}%` })),
    ...categories.map((c) => ({ kind: "PRODUCT_CATEGORY" as const, key: c, label: `Category: ${c}` })),
  ];

  return (
    <Card>
      <CardHeader className="pb-2">
        <CardTitle className="text-base">Accounts, and where each line posts</CardTitle>
      </CardHeader>
      <CardContent className="space-y-4 text-sm">
        <p className="text-muted-foreground">
          Your accounting package&apos;s own codes. CCOS exports to it and keeps no ledger of its own.
        </p>
        <div className="flex flex-wrap gap-2">
          {accounts.map((a) => (
            <span key={a.id} className="rounded border px-2 py-0.5 tabular-nums">
              {a.code} · {a.name}
            </span>
          ))}
          {accounts.length === 0 && <span className="text-muted-foreground">No accounts yet.</span>}
        </div>
        {canWrite && (
          <form
            className="flex flex-wrap items-end gap-2"
            onSubmit={(e) => {
              e.preventDefault();
              void act(() => addAccount(code, name), `Account ${code} added.`).then(() => { setCode(""); setName(""); });
            }}
          >
            <Input aria-label="Account code" placeholder="Code, e.g. 5010" className="w-36"
                   value={code} onChange={(e) => setCode(e.target.value)} />
            <Input aria-label="Account name" placeholder="Name" className="w-64"
                   value={name} onChange={(e) => setName(e.target.value)} />
            <Button size="sm" type="submit" disabled={!code.trim() || !name.trim()}>Add account</Button>
          </form>
        )}

        <Table>
          <TableHeader>
            <TableRow><TableHead>Lines for</TableHead><TableHead>Post to</TableHead></TableRow>
          </TableHeader>
          <TableBody>
            {rows.map((r) => (
              <TableRow key={`${r.kind}:${r.key}`}>
                <TableCell>{r.label}</TableCell>
                <TableCell>
                  <select
                    aria-label={`Account for ${r.label}`}
                    className="rounded border bg-background px-2 py-1"
                    disabled={!canWrite || accounts.length === 0}
                    value={mapped(r.kind, r.key)}
                    onChange={(e) => void act(
                      () => setMapping(r.kind, r.key, e.target.value || null), "Saved.")}
                  >
                    <option value="">— not mapped —</option>
                    {accounts.filter((a) => a.active).map((a) => (
                      <option key={a.id} value={a.id}>{a.code} · {a.name}</option>
                    ))}
                  </select>
                </TableCell>
              </TableRow>
            ))}
          </TableBody>
        </Table>
        {canWrite && (
          <form
            className="flex items-end gap-2"
            onSubmit={(e) => {
              e.preventDefault();
              const first = accounts.find((a) => a.active);
              if (!first) return;
              void act(() => setMapping("TAX", rate.trim(), first.id), `Tax at ${rate}% added — choose its account above.`)
                .then(() => setRate(""));
            }}
          >
            <Input aria-label="Tax rate" placeholder="Tax %, e.g. 11" className="w-36"
                   value={rate} onChange={(e) => setRate(e.target.value)} />
            <Button size="sm" variant="secondary" type="submit"
                    disabled={!/^\d+(\.\d+)?$/.test(rate.trim()) || accounts.length === 0}>
              Add a tax rate
            </Button>
          </form>
        )}
      </CardContent>
    </Card>
  );
}

function WaitingCard({ waiting, canWrite, act }: { waiting: WaitingInvoice[]; canWrite: boolean; act: Act }) {
  const [picked, setPicked] = useState<string[]>([]);
  const [note, setNote] = useState("");
  const ready = waiting.filter((w) => !w.problems);

  return (
    <Card>
      <CardHeader className="pb-2">
        <CardTitle className="text-base">Waiting to export ({waiting.length})</CardTitle>
      </CardHeader>
      <CardContent className="space-y-3 text-sm">
        {waiting.length === 0 ? (
          <p className="text-muted-foreground">No approved invoice is waiting.</p>
        ) : (
          <Table>
            <TableHeader>
              <TableRow>
                <TableHead className="w-8"><span className="sr-only">Choose</span></TableHead>
                <TableHead>Invoice</TableHead><TableHead>Supplier</TableHead>
                <TableHead>Date</TableHead><TableHead className="text-right">Total</TableHead>
                <TableHead>Ready?</TableHead>
              </TableRow>
            </TableHeader>
            <TableBody>
              {waiting.map((w) => (
                <TableRow key={w.invoiceId}>
                  <TableCell>
                    <input
                      type="checkbox" aria-label={`Export ${w.invoiceNumber}`}
                      disabled={!canWrite || !!w.problems}
                      checked={picked.includes(w.invoiceId)}
                      onChange={(e) => setPicked(e.target.checked
                        ? [...picked, w.invoiceId] : picked.filter((p) => p !== w.invoiceId))}
                    />
                  </TableCell>
                  <TableCell>{w.invoiceNumber}</TableCell>
                  <TableCell>{w.supplier ?? "—"}</TableCell>
                  <TableCell className="tabular-nums">{w.invoiceDate}</TableCell>
                  <TableCell className="text-right"><CurrencyDisplay value={String(w.totalAmount)} /></TableCell>
                  <TableCell className={w.problems ? "text-destructive" : "text-muted-foreground"}>
                    {w.problems ?? "Ready"}
                  </TableCell>
                </TableRow>
              ))}
            </TableBody>
          </Table>
        )}
        {canWrite && ready.length > 0 && (
          <div className="flex flex-wrap items-center gap-2">
            <Button size="sm" variant="ghost" onClick={() => setPicked(ready.map((r) => r.invoiceId))}>
              Choose all {ready.length} ready
            </Button>
            <Input aria-label="Batch note" placeholder="Note, e.g. November" className="w-56"
                   value={note} onChange={(e) => setNote(e.target.value)} />
            <Button size="sm" disabled={picked.length === 0}
                    onClick={() => void act(() => createExport(picked, note),
                      `Exported ${picked.length} invoice${picked.length === 1 ? "" : "s"}.`)
                      .then(() => { setPicked([]); setNote(""); })}>
              Export {picked.length || ""}
            </Button>
          </div>
        )}
      </CardContent>
    </Card>
  );
}

function BatchesCard({ batches, canWrite, act }: { batches: ExportBatch[]; canWrite: boolean; act: Act }) {
  const [open, setOpen] = useState<string | null>(null);
  const [journal, setJournal] = useState<JournalLine[]>([]);
  const [reason, setReason] = useState("");

  const show = async (id: string) => {
    if (open === id) { setOpen(null); return; }
    setJournal(await fetchJournal(id));
    setOpen(id);
  };
  const csv = (b: ExportBatch, lines: JournalLine[]) => downloadCsv(
    `accounting-export-${b.createdAt.slice(0, 10)}-${b.id.slice(0, 8)}.csv`,
    toCsv(["Invoice", "Date", "Supplier", "Account", "Cost centre", "Description", "Debit", "Credit"],
      lines.map((l) => [l.invoiceNumber, l.invoiceDate, l.supplier ?? "", l.account ?? "",
        l.costCentre ?? "", l.description ?? "", l.debit, l.credit])),
  );

  return (
    <Card>
      <CardHeader className="pb-2">
        <CardTitle className="text-base">Batches</CardTitle>
      </CardHeader>
      <CardContent className="space-y-3 text-sm">
        {batches.length === 0 && <p className="text-muted-foreground">Nothing exported yet.</p>}
        {batches.map((b) => (
          <div key={b.id} className="space-y-2 rounded-md border p-3">
            <div className="flex flex-wrap items-center gap-2">
              <span className="font-medium tabular-nums">{b.createdAt.slice(0, 16).replace("T", " ")}</span>
              {b.note && <span>· {b.note}</span>}
              <span className="text-muted-foreground">
                · {b.invoiceCount} invoice{b.invoiceCount === 1 ? "" : "s"} ·{" "}
                <CurrencyDisplay value={String(b.totalAmount)} /> · {b.posted} posted, {b.pending} waiting, {b.failed} failed
              </span>
              <Button size="sm" variant="ghost" className="ml-auto" aria-expanded={open === b.id}
                      onClick={() => void show(b.id)}>
                {open === b.id ? "Hide journal" : "Journal"}
              </Button>
            </div>
            {open === b.id && (
              <div className="space-y-2">
                <Table>
                  <TableHeader>
                    <TableRow>
                      <TableHead>Invoice</TableHead><TableHead>Account</TableHead>
                      <TableHead>Description</TableHead>
                      <TableHead className="text-right">Debit</TableHead><TableHead className="text-right">Credit</TableHead>
                    </TableRow>
                  </TableHeader>
                  <TableBody>
                    {journal.map((l, i) => (
                      <TableRow key={i}>
                        <TableCell>{l.invoiceNumber}</TableCell>
                        <TableCell className="tabular-nums">{l.account ?? "—"}</TableCell>
                        <TableCell>{l.description ?? ""}</TableCell>
                        <TableCell className="text-right">{l.debit ? <CurrencyDisplay value={String(l.debit)} /> : ""}</TableCell>
                        <TableCell className="text-right">{l.credit ? <CurrencyDisplay value={String(l.credit)} /> : ""}</TableCell>
                      </TableRow>
                    ))}
                  </TableBody>
                </Table>
                <div className="flex flex-wrap items-center gap-2">
                  <Button size="sm" variant="secondary" onClick={() => csv(b, journal)}>Download CSV</Button>
                  {canWrite && b.pending > 0 && (
                    <>
                      <Button size="sm" onClick={() => void act(() => recordResult(b.id, "POSTED"),
                        "Marked as posted.")}>
                        Imported — mark posted
                      </Button>
                      <Input aria-label="Why it failed" placeholder="Why it failed" className="w-56"
                             value={reason} onChange={(e) => setReason(e.target.value)} />
                      <Button size="sm" variant="ghost" disabled={!reason.trim()}
                              onClick={() => void act(() => recordResult(b.id, "FAILED", reason),
                                "Marked as failed; those invoices can be exported again.").then(() => setReason(""))}>
                        Mark failed
                      </Button>
                    </>
                  )}
                </div>
              </div>
            )}
          </div>
        ))}
      </CardContent>
    </Card>
  );
}
