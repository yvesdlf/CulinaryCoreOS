// ---------------------------------------------------------------------------
// Candidates for one approved hiring request
// ---------------------------------------------------------------------------
// Each step is a person's decision, and the screen says so: there is no
// score, no ranking and no "auto-reject". An interview records an outcome as
// advice; moving the candidate on is a separate click by somebody. Every rule
// (order of stages, a reason to decline, no hire without an accepted offer)
// is the database's, and its words are shown as they are.
// ---------------------------------------------------------------------------

import { useEffect, useState } from "react";
import { toast } from "sonner";

import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import {
  Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle,
} from "@/components/ui/dialog";
import {
  addCandidate, decideOffer, eraseCandidate, fetchCandidates, hireCandidate, makeOffer,
  moveCandidate, recordInterview, NEXT_STAGE, OPEN_STAGES,
  type Candidate, type HiringRequest,
} from "@/data/repository";

const STAGE_LABEL: Record<Candidate["stage"], string> = {
  APPLIED: "applied", SCREENING: "screening", INTERVIEW: "interview", OFFER: "offer",
  HIRED: "hired", NOT_SELECTED: "not selected", WITHDRAWN: "withdrawn",
};

export function CandidatesDialog({
  request, canWrite, isOwner, onClose, onChanged,
}: {
  request: HiringRequest;
  canWrite: boolean;
  isOwner: boolean;
  onClose: () => void;
  onChanged: () => void;
}) {
  const [rows, setRows] = useState<Candidate[]>([]);
  const [loading, setLoading] = useState(true);
  const [name, setName] = useState("");
  const [email, setEmail] = useState("");
  const [phone, setPhone] = useState("");
  const [source, setSource] = useState("");

  async function load() {
    try {
      setRows(await fetchCandidates(request.id));
    } catch (err) {
      toast.error("Could not read the candidates", {
        description: err instanceof Error ? err.message : String(err),
      });
    } finally {
      setLoading(false);
    }
  }
  useEffect(() => { void load(); }, [request.id]);

  /** Run one step, show the database's refusal if there is one, reload. */
  async function step(label: string, fn: () => Promise<unknown>) {
    try {
      await fn();
      toast.success(label);
      await load();
      onChanged();
    } catch (err) {
      toast.error("Not done", { description: err instanceof Error ? err.message : String(err) });
    }
  }

  const open = request.status === "APPROVED";

  return (
    <Dialog open onOpenChange={(o) => !o && onClose()}>
      <DialogContent className="max-h-[90vh] overflow-y-auto sm:max-w-3xl">
        <DialogHeader>
          <DialogTitle>Candidates for {request.reference}</DialogTitle>
          <DialogDescription>
            {request.headcount} to hire. Every move is a person&apos;s decision,
            recorded with their name; declining somebody needs a reason.
            Candidates who are not hired are kept until their retention date,
            then an owner erases them.
          </DialogDescription>
        </DialogHeader>

        {open && canWrite && (
          <form
            className="grid gap-2 rounded-lg border p-3 sm:grid-cols-5"
            onSubmit={(e) => {
              e.preventDefault();
              void step("Candidate added", () => addCandidate({
                hiringRequestId: request.id, fullName: name.trim(),
                email: email.trim() || null, phone: phone.trim() || null,
                source: source.trim() || null,
              })).then(() => { setName(""); setEmail(""); setPhone(""); setSource(""); });
            }}
          >
            <div className="space-y-1 sm:col-span-2">
              <Label htmlFor="cand-name">Name</Label>
              <Input id="cand-name" value={name} onChange={(e) => setName(e.target.value)} />
            </div>
            <div className="space-y-1">
              <Label htmlFor="cand-email">Email</Label>
              <Input id="cand-email" type="email" value={email} onChange={(e) => setEmail(e.target.value)} />
            </div>
            <div className="space-y-1">
              <Label htmlFor="cand-phone">Phone</Label>
              <Input id="cand-phone" value={phone} onChange={(e) => setPhone(e.target.value)} />
            </div>
            <div className="space-y-1">
              <Label htmlFor="cand-source">Found through</Label>
              <Input id="cand-source" value={source} onChange={(e) => setSource(e.target.value)} />
            </div>
            <div className="sm:col-span-5">
              <Button type="submit" size="sm" disabled={name.trim() === ""}>Add candidate</Button>
            </div>
          </form>
        )}

        {loading ? (
          <p className="py-6 text-center text-sm text-muted-foreground">Loading…</p>
        ) : rows.length === 0 ? (
          <p className="py-6 text-center text-sm text-muted-foreground">
            {open ? "No candidates yet." : "No candidates were recorded against this request."}
          </p>
        ) : (
          <ul className="space-y-2">
            {rows.map((c) => (
              <CandidateRow key={c.id} c={c} canWrite={canWrite} isOwner={isOwner} step={step} />
            ))}
          </ul>
        )}
      </DialogContent>
    </Dialog>
  );
}

function CandidateRow({
  c, canWrite, isOwner, step,
}: {
  c: Candidate;
  canWrite: boolean;
  isOwner: boolean;
  step: (label: string, fn: () => Promise<unknown>) => Promise<void>;
}) {
  const [declining, setDeclining] = useState(false);
  const [reason, setReason] = useState("");
  const [when, setWhen] = useState("");
  const [outcome, setOutcome] = useState<"PENDING" | "PROCEED" | "DO_NOT_PROCEED">("PENDING");
  const [start, setStart] = useState("");
  const [salary, setSalary] = useState("");
  const [number, setNumber] = useState("");
  const [requestRef, setRequestRef] = useState("");

  const isOpen = OPEN_STAGES.includes(c.stage);
  const next = NEXT_STAGE[c.stage];
  const liveOffer = c.offers.find((o) => ["DRAFT", "SENT", "ACCEPTED"].includes(o.status));
  const label = c.erasedAt ? "Erased candidate" : c.employeeName ?? c.fullName ?? "—";

  return (
    <li className="space-y-2 rounded-lg border p-3 text-sm">
      <div className="flex flex-wrap items-center gap-2">
        <span className="font-medium">{label}</span>
        <Badge variant={c.stage === "HIRED" ? "default" : isOpen ? "secondary" : "outline"}>
          {STAGE_LABEL[c.stage]}
        </Badge>
        {c.email && <span className="text-muted-foreground">{c.email}</span>}
        {c.phone && <span className="text-muted-foreground">{c.phone}</span>}
        <span className="ml-auto text-xs text-muted-foreground">
          {c.stageChangedByEmail ? `moved by ${c.stageChangedByEmail}` : "added"}
          {" · "}{c.stageChangedAt.slice(0, 10)}
        </span>
      </div>
      {c.decisionReason && <p className="text-muted-foreground">Reason: {c.decisionReason}</p>}
      {c.interviews.map((i) => (
        <p key={i.id} className="text-muted-foreground">
          Interview {i.scheduledAt.slice(0, 16).replace("T", " ")}
          {i.interviewerEmail ? ` with ${i.interviewerEmail}` : ""}: {i.outcome.toLowerCase().replace(/_/g, " ")}
          {i.notes ? ` — ${i.notes}` : ""}
        </p>
      ))}
      {c.offers.map((o) => (
        <p key={o.id} className="text-muted-foreground">
          Offer: start {o.startDate}
          {o.monthlySalary !== null ? `, ${o.monthlySalary.toLocaleString()} a month` : ""} — {o.status.toLowerCase()}
        </p>
      ))}

      {canWrite && isOpen && (
        <div className="flex flex-wrap items-end gap-2">
          {next && (
            <Button size="xs" onClick={() => void step(`Moved to ${STAGE_LABEL[next]}`, () => moveCandidate(c.id, next))}>
              Move to {STAGE_LABEL[next]}
            </Button>
          )}
          <Button size="xs" variant="outline" onClick={() => setDeclining((d) => !d)}>Not selected…</Button>
          <Button size="xs" variant="ghost"
            onClick={() => void step("Marked withdrawn", () => moveCandidate(c.id, "WITHDRAWN"))}>
            They withdrew
          </Button>
        </div>
      )}

      {canWrite && isOpen && declining && (
        <div className="flex flex-wrap items-end gap-2">
          <div className="min-w-64 flex-1 space-y-1">
            <Label htmlFor={`why-${c.id}`}>Why not selected</Label>
            <Input id={`why-${c.id}`} value={reason} onChange={(e) => setReason(e.target.value)} />
          </div>
          <Button size="xs" variant="destructive" disabled={reason.trim() === ""}
            onClick={() => void step("Recorded as not selected",
              () => moveCandidate(c.id, "NOT_SELECTED", reason.trim()))}>
            Record decision
          </Button>
        </div>
      )}

      {canWrite && c.stage === "INTERVIEW" && (
        <div className="flex flex-wrap items-end gap-2">
          <div className="space-y-1">
            <Label htmlFor={`when-${c.id}`}>Interview</Label>
            <Input id={`when-${c.id}`} type="datetime-local" value={when} onChange={(e) => setWhen(e.target.value)} />
          </div>
          <div className="space-y-1">
            <Label htmlFor={`outcome-${c.id}`}>Your view</Label>
            <select id={`outcome-${c.id}`} className="h-9 rounded-md border bg-transparent px-2"
              value={outcome} onChange={(e) => setOutcome(e.target.value as typeof outcome)}>
              <option value="PENDING">not decided</option>
              <option value="PROCEED">proceed</option>
              <option value="DO_NOT_PROCEED">do not proceed</option>
            </select>
          </div>
          <Button size="xs" variant="outline" disabled={when === ""}
            onClick={() => void step("Interview recorded", () => recordInterview({
              candidateId: c.id, scheduledAt: new Date(when).toISOString(), outcome, notes: null,
            }))}>
            Record interview
          </Button>
        </div>
      )}

      {canWrite && c.stage === "OFFER" && !liveOffer && (
        <div className="flex flex-wrap items-end gap-2">
          <div className="space-y-1">
            <Label htmlFor={`start-${c.id}`}>Start date</Label>
            <Input id={`start-${c.id}`} type="date" value={start} onChange={(e) => setStart(e.target.value)} />
          </div>
          <div className="space-y-1">
            <Label htmlFor={`salary-${c.id}`}>Monthly salary</Label>
            <Input id={`salary-${c.id}`} inputMode="decimal" value={salary} onChange={(e) => setSalary(e.target.value)} />
          </div>
          <Button size="xs" disabled={start === ""}
            onClick={() => void step("Offer recorded", () => makeOffer({
              candidateId: c.id, startDate: start,
              monthlySalary: salary.trim() === "" ? null : Number(salary),
            }))}>
            Record offer
          </Button>
        </div>
      )}

      {canWrite && liveOffer && liveOffer.status !== "ACCEPTED" && (
        <div className="flex flex-wrap gap-2">
          <Button size="xs" onClick={() => void step("Offer accepted", () => decideOffer(liveOffer.id, "ACCEPTED"))}>
            They accepted
          </Button>
          <Button size="xs" variant="outline" onClick={() => void step("Offer declined", () => decideOffer(liveOffer.id, "DECLINED"))}>
            They declined
          </Button>
        </div>
      )}

      {canWrite && c.stage === "OFFER" && liveOffer?.status === "ACCEPTED" && (
        <div className="flex flex-wrap items-end gap-2">
          <div className="space-y-1">
            <Label htmlFor={`num-${c.id}`}>Employee number</Label>
            <Input id={`num-${c.id}`} value={number} onChange={(e) => setNumber(e.target.value)} />
          </div>
          <Button size="xs" disabled={number.trim() === ""}
            onClick={() => void step("Hired: their staff record is made", () => hireCandidate(c.id, number.trim()))}>
            Hire
          </Button>
        </div>
      )}

      {isOwner && !isOpen && c.stage !== "HIRED" && !c.erasedAt && (
        <div className="flex flex-wrap items-end gap-2">
          <p className="text-xs text-muted-foreground">
            {c.retainUntil ? `Kept until ${c.retainUntil}.` : ""}
          </p>
          <div className="space-y-1">
            <Label htmlFor={`ref-${c.id}`}>Request reference</Label>
            <Input id={`ref-${c.id}`} value={requestRef} onChange={(e) => setRequestRef(e.target.value)}
              placeholder="e.g. the email asking for erasure" />
          </div>
          <Button size="xs" variant="destructive" disabled={requestRef.trim() === ""}
            onClick={() => void step("Candidate erased", () => eraseCandidate(c.id, requestRef.trim()))}>
            Erase
          </Button>
        </div>
      )}
    </li>
  );
}
