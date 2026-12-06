// ---------------------------------------------------------------------------
// The staff portal
// ---------------------------------------------------------------------------
// What somebody who works here sees when they sign in. Not a cut-down version
// of the management app — a different application, showing one person's
// working life: what has been sent to them, the training they owe, their rota,
// their hours and their leave.
//
// It is a separate screen rather than a filtered dashboard because the two
// have almost nothing in common. A commis chef does not want a food cost
// percentage with the numbers removed; they want to know whether they are on
// tomorrow and whether their food safety certificate has run out.
//
// Nothing here is a security boundary. A portal account is not an organisation
// member, so every table in the database already refuses it by default and the
// only rows it can reach are the ones migration 0041 opened, each keyed to its
// own employee record. This screen decides what is worth showing, not what is
// allowed.
// ---------------------------------------------------------------------------

import { useEffect, useMemo, useState } from "react";
import { EmptyState } from "@/components/shared/empty-state";
import {
  CalendarDays, GraduationCap, Inbox, LogOut, House,
  Check, Paperclip, FileText,
  CalendarRange,
} from "lucide-react";
import { toast } from "sonner";

import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { Textarea } from "@/components/ui/textarea";
import { Badge } from "@/components/ui/badge";
import { Tabs, TabsContent, TabsList, TabsTrigger } from "@/components/ui/tabs";
import {
  Dialog, DialogContent, DialogDescription, DialogFooter, DialogHeader, DialogTitle,
} from "@/components/ui/dialog";
import {
  Select, SelectContent, SelectItem, SelectTrigger, SelectValue,
} from "@/components/ui/select";
import {
  fetchMyDocuments, markDocumentRead, fetchMyTraining,
  fetchMyExam, submitExam, fetchMyShifts, fetchOpenShifts, claimOpenShift, fetchMyOpenPunch, clockIn, clockOut,
  fetchMyLeave, fetchLeaveTypes, fetchMyCarriedLeave, requestLeave, signedFileUrl,
  fetchCalendar, fetchMyRequests, fetchBoardPosts,
  type CalendarEntry, type StaffRequest, type BoardPost,
  type MyProfile, type MyDocument, type MyTraining, type MyExamQuestion,
  type MyShift, type MyLeave, type MyCarriedLeave, type ExamResult,
} from "@/data/repository";
import type { LeaveType } from "@/engine/people";
import { LanguagePicker } from "@/components/shared/language-picker";
import { useT } from "@/stores/locale-store";
import { PortalHome } from "@/components/portal/home";
import { ReportTab, ChecksTab, RoomsTab } from "@/components/portal/floor";
import { useAuthStore } from "@/stores/auth-store";

const KIND_LABEL: Record<string, string> = {
  NEWSLETTER: "Newsletter", ROTA: "Rota", TRAINING: "Training",
  POLICY: "Policy", PAYSLIP: "Payslip", OTHER: "Notice",
};

/** Ask the browser where we are. Resolves to null rather than throwing. */
function currentPosition(): Promise<
  { latitude: number; longitude: number; accuracy: number } | null
> {
  return new Promise((resolve) => {
    if (!("geolocation" in navigator)) return resolve(null);
    navigator.geolocation.getCurrentPosition(
      (p) =>
        resolve({
          latitude: p.coords.latitude,
          longitude: p.coords.longitude,
          accuracy: p.coords.accuracy,
        }),
      // A refusal is not an error to report: the database decides what to do
      // with a punch that has no location, and it records that it had none.
      () => resolve(null),
      { enableHighAccuracy: true, timeout: 10000, maximumAge: 60000 },
    );
  });
}

export function StaffPortalPage({ profile }: { profile: MyProfile }) {
  const t = useT();
  const signOut = useAuthStore((s) => s.signOut);
  const [documents, setDocuments] = useState<MyDocument[]>([]);
  const [training, setTraining] = useState<MyTraining[]>([]);
  const [shifts, setShifts] = useState<MyShift[]>([]);
  const [openShifts, setOpenShifts] = useState<MyShift[]>([]);
  const [leave, setLeave] = useState<MyLeave[]>([]);
  const [leaveTypes, setLeaveTypes] = useState<LeaveType[]>([]);
  const [carried, setCarried] = useState<MyCarriedLeave[]>([]);
  const [openPunch, setOpenPunch] = useState<{ id: string; clockInAt: string } | null>(null);
  const [loading, setLoading] = useState(true);
  const [punching, setPunching] = useState(false);
  const [reading, setReading] = useState<MyDocument | null>(null);
  const [sitting, setSitting] = useState<MyTraining | null>(null);
  const [applying, setApplying] = useState(false);
  const [calendar, setCalendar] = useState<CalendarEntry[]>([]);
  const [requests, setRequests] = useState<StaffRequest[]>([]);
  const [board, setBoard] = useState<BoardPost[]>([]);
  const [tab, setTab] = useState("home");

  async function load() {
    setLoading(true);
    try {
      const [d, t, s, l, lt, p, cy] = await Promise.all([
        fetchMyDocuments(), fetchMyTraining(), fetchMyShifts(),
        fetchMyLeave(), fetchLeaveTypes(), fetchMyOpenPunch(),
        // Tolerated as empty: a venue that has never closed a leave year has
        // no carry-over, which is not an error and must not blank the page.
        fetchMyCarriedLeave().catch(() => []),
      ]);
      // Allowed to fail on its own: no open shifts is the usual answer.
      setOpenShifts(await fetchOpenShifts().catch(() => []));
      setDocuments(d); setTraining(t); setShifts(s);
      setLeave(l); setLeaveTypes(lt); setOpenPunch(p); setCarried(cy);

      /*
       * The home screen's own data, fetched separately and allowed to fail.
       *
       * A venue with no holidays entered and nothing on the board should still
       * get a working portal — losing "coming up" is not a reason to show an
       * error where somebody's rota should be.
       */
      const [cal, reqs, posts] = await Promise.all([
        fetchCalendar().catch(() => []),
        fetchMyRequests().catch(() => []),
        fetchBoardPosts().catch(() => []),
      ]);
      setCalendar(cal); setRequests(reqs); setBoard(posts);
    } catch (err) {
      toast.error("Could not load your details", {
        description: err instanceof Error ? err.message : String(err),
      });
    } finally { setLoading(false); }
  }

  useEffect(() => { void load();   }, []);

  async function punch() {
    setPunching(true);
    try {
      if (openPunch) {
        await clockOut(openPunch.id, 0);
        toast.success("Clocked out");
      } else {
        const position = await currentPosition();
        await clockIn(profile.employeeId, null, position);
        toast.success("Clocked in", {
          description: position
            ? "Recorded at the venue."
            : "Your device did not share a location, so this punch is flagged.",
        });
      }
      setOpenPunch(await fetchMyOpenPunch());
    } catch (err) {
      // The geofence message names the distance and the area, which is the
      // only useful thing to say to somebody standing in the wrong place.
      toast.error("Not recorded", {
        description: err instanceof Error ? err.message : String(err),
      });
    } finally { setPunching(false); }
  }

  return (
    <div className="mx-auto min-h-svh w-full max-w-4xl px-4 py-6 sm:px-6">
      <header className="mb-6 flex flex-wrap items-start justify-between gap-4">
        <div>
          <p className="text-sm text-muted-foreground">{profile.venueName}</p>
          <h1 className="text-2xl font-semibold tracking-tight">
            {profile.firstName} {profile.lastName}
          </h1>
          <p className="text-sm text-muted-foreground">
            {[profile.jobTitle, profile.department].filter(Boolean).join(" · ")}
            {profile.managerName &&
              ` · ${t("portal.reportsTo", { name: profile.managerName })}`}
          </p>
        </div>
        {/* Beside Sign out, which is where somebody who opened the portal in
            the wrong language looks first. */}
        <LanguagePicker className="ml-auto" />
        <Button variant="ghost" onClick={() => void signOut()}>
          <LogOut aria-hidden="true" /> {t("portal.signOut")}
        </Button>
      </header>





      <Tabs value={tab} onValueChange={(v) => setTab(v ?? "home")} className="mt-6">
        {/* A grid on a phone rather than one row: the row ran past the right
            edge and hid the floor's three tabs, and a tab you cannot see is
            not a feature. From tablet width up it is the usual single row.

            The icons come off below `sm`, and that is the grid's own doing.
            Tailwind's `grid-cols-4` is `minmax(0, 1fr)`, so each cell is
            exactly a quarter and cannot grow; `TabsTrigger` is
            `whitespace-nowrap` with no `min-w-0`, so a label too wide for its
            quarter is not wrapped, shrunk or clipped — it is painted straight
            over the neighbouring tab. Measured: at 390px "Training (0)" needs
            91px of an 85px cell, and at 320px "Inbox (0)", "Training (0)" and
            "My rota" overflow by 8, 16 and 3 pixels. The graduation cap sat on
            top of "Inbox (0)".

            An icon is `size-4` plus a `gap-1.5`, so dropping it returns 22px
            and costs nothing that is read: every one is `aria-hidden`, and the
            label beside it already says the same word. Truncating instead
            would have eaten the counts, which are the only part of "Inbox (0)"
            a porter is checking.

            That is not enough on its own. "Training (0)" wants 92px with no
            icon at all, and the cell is 85px at 390px and 68px at 320px, so
            the labels also wrap below `sm`. Wrapping rather than shaving the
            padding down until this one English word fits, because that is a
            fix that breaks the first time somebody translates this screen —
            and this is the screen written for the floor, which is the likeliest
            part of the product to be read in another language.

            `items-stretch` because `h-auto` stops the triggers filling their
            grid row, and a 36px tab sitting beside a 50px one in the same row
            reads as a mistake: the active tab is drawn as a filled box, so the
            difference is visible, not theoretical. */}
        <TabsList className="grid w-full grid-cols-4 gap-1 group-data-horizontal/tabs:h-auto sm:flex sm:w-fit max-sm:items-stretch [&>*]:min-h-9 [&_svg]:hidden sm:[&_svg]:block [&_[data-slot=tabs-trigger]]:h-auto [&_[data-slot=tabs-trigger]]:py-1 [&_[data-slot=tabs-trigger]]:text-center [&_[data-slot=tabs-trigger]]:whitespace-normal sm:[&_[data-slot=tabs-trigger]]:whitespace-nowrap">
          <TabsTrigger value="home">
            <House aria-hidden="true" /> {t("portal.tab.home")}
          </TabsTrigger>
          <TabsTrigger value="inbox">
            <Inbox aria-hidden="true" /> {t("portal.tab.inbox")} ({documents.length})
          </TabsTrigger>
          <TabsTrigger value="training">
            <GraduationCap aria-hidden="true" /> {t("portal.tab.training")} ({training.length})
          </TabsTrigger>
          <TabsTrigger value="rota">
            <CalendarDays aria-hidden="true" /> {t("portal.tab.rota")}
          </TabsTrigger>
          <TabsTrigger value="leave">{t("portal.tab.leave")} ({leave.length})</TabsTrigger>
          <TabsTrigger value="report">{t("portal.tab.report")}</TabsTrigger>
          <TabsTrigger value="checks">{t("portal.tab.checks")}</TabsTrigger>
          <TabsTrigger value="rooms">{t("portal.tab.rooms")}</TabsTrigger>
        </TabsList>

        {/* The floor's own jobs (0084): each tab loads its own data, so a
            venue without rooms or forms still gets a working portal. */}
        <TabsContent value="report" className="mt-4"><ReportTab /></TabsContent>
        <TabsContent value="checks" className="mt-4"><ChecksTab /></TabsContent>
        <TabsContent value="rooms" className="mt-4"><RoomsTab /></TabsContent>

        <TabsContent value="home" className="mt-4">
          <PortalHome
            profile={profile}
            documents={documents}
            training={training}
            shifts={shifts}
            leave={leave}
            leaveTypes={leaveTypes}
            carried={carried}
            calendar={calendar}
            requests={requests}
            board={board}
            openPunch={openPunch}
            punching={punching}
            /* Approvals are a manager's view and are not built yet; the
               section appears the moment there is something to put in it. */
            toApprove={[]}
            onPunch={() => void punch()}
            onOpenTab={setTab}
            onRequestLeave={() => setApplying(true)}
            onNewRequest={() => setApplying(true)}
            onOpenDocument={setReading}
          />
        </TabsContent>

        <TabsContent value="inbox" className="mt-4 space-y-2">
          {loading ? (
            <p className="py-12 text-center text-sm text-muted-foreground">Loading…</p>
          ) : documents.length === 0 ? (
            <EmptyState icon={Inbox} title="Nothing has been sent to you">
              Policies, notices and payslips from HR arrive here. Anything needing you to
              confirm you have read it will say so — and only you can confirm it.
            </EmptyState>
          ) : documents.map((d) => (
            <button
              key={d.recipientId}
              type="button"
              onClick={() => setReading(d)}
              className={`flex w-full flex-wrap items-center gap-3 rounded-lg border p-3 text-left hover:bg-muted/40 ${
                d.readAt ? "border-border" : "border-primary/40 bg-primary/5"
              }`}
            >
              <Badge variant={d.readAt ? "outline" : "default"}>
                {KIND_LABEL[d.kind] ?? d.kind}
              </Badge>
              <span className="flex-1 font-medium">{d.title}</span>
              {d.filePath && <Paperclip className="size-4 text-muted-foreground" aria-hidden="true" />}
              {d.requiresAcknowledgement && !d.acknowledgedAt && (
                <span className="text-xs text-status-warning">needs acknowledgement</span>
              )}
              <span className="text-xs text-muted-foreground">
                {d.publishedAt ? new Date(d.publishedAt).toLocaleDateString() : ""}
              </span>
            </button>
          ))}
        </TabsContent>

        <TabsContent value="training" className="mt-4 space-y-2">
          {training.length === 0 ? (
            <EmptyState icon={GraduationCap} title="No training assigned">
              Courses and exams appear here when somebody assigns them. Anything that
              grants a certificate is what lets you be rostered to the roles that need
              one.
            </EmptyState>
          ) : training.map((t) => (
            <div key={t.assignmentId} className="flex flex-wrap items-center gap-3 rounded-lg border p-3">
              <div className="min-w-48 flex-1">
                <p className="font-medium">{t.courseTitle}</p>
                <p className="text-sm text-muted-foreground">
                  {t.completedOn
                    ? `Completed ${t.completedOn}${t.score !== null ? ` — ${t.score}%` : ""}`
                    : t.dueOn
                      ? `Due ${t.dueOn}`
                      : "No due date"}
                </p>
              </div>
              {t.completedOn ? (
                <Badge variant={t.passed ? "default" : "destructive"}>
                  {t.passed ? "passed" : "not passed"}
                </Badge>
              ) : t.hasExam ? (
                <Button size="sm" onClick={() => setSitting(t)}>Sit the exam</Button>
              ) : (
                <Badge variant="outline">no exam</Badge>
              )}
            </div>
          ))}
        </TabsContent>

        <TabsContent value="rota" className="mt-4 space-y-2">
          {openShifts.length > 0 && (
            <section aria-labelledby="open-shifts" className="space-y-2 rounded-lg border border-dashed p-3">
              <h2 id="open-shifts" className="text-sm font-medium">Open shifts you can take</h2>
              {openShifts.map((s) => (
                <div key={s.id} className="flex flex-wrap items-center justify-between gap-3">
                  <p className="text-sm">
                    {new Date(s.startsAt).toLocaleDateString([], { weekday: "long", day: "numeric", month: "short" })}
                    {", "}
                    <span className="tabular-nums">
                      {new Date(s.startsAt).toLocaleTimeString([], { hour: "2-digit", minute: "2-digit" })}
                      {" – "}
                      {new Date(s.endsAt).toLocaleTimeString([], { hour: "2-digit", minute: "2-digit" })}
                    </span>
                  </p>
                  <Button size="sm" variant="outline" onClick={async () => {
                    try {
                      await claimOpenShift(s.id);
                      toast.success("The shift is yours", { description: "Your manager has been told." });
                      void load();
                    } catch (err) {
                      toast.error("Could not take it", {
                        description: err instanceof Error ? err.message : String(err),
                      });
                    }
                  }}>Take this shift</Button>
                </div>
              ))}
            </section>
          )}
          {shifts.length === 0 ? (
            <EmptyState icon={CalendarRange} title="No rota published for you">
              Your shifts appear here once the rota is published. A draft is not a
              promise, so nothing is shown until it is committed.
            </EmptyState>
          ) : shifts.map((s) => (
            <div key={s.id} className="flex flex-wrap items-center justify-between gap-3 rounded-lg border p-3">
              <div>
                <p className="font-medium">
                  {new Date(s.startsAt).toLocaleDateString([], {
                    weekday: "long", day: "numeric", month: "short",
                  })}
                </p>
                {s.notes && <p className="text-sm text-muted-foreground">{s.notes}</p>}
              </div>
              <p className="tabular-nums">
                {new Date(s.startsAt).toLocaleTimeString([], { hour: "2-digit", minute: "2-digit" })}
                {" – "}
                {new Date(s.endsAt).toLocaleTimeString([], { hour: "2-digit", minute: "2-digit" })}
                {s.breakMinutes > 0 && (
                  <span className="ml-2 text-xs text-muted-foreground">
                    {s.breakMinutes} min break
                  </span>
                )}
              </p>
            </div>
          ))}
        </TabsContent>

        <TabsContent value="leave" className="mt-4 space-y-3">
          <div className="flex justify-end">
            <Button onClick={() => setApplying(true)}>
              <CalendarDays aria-hidden="true" /> Apply for leave
            </Button>
          </div>
          {leave.length === 0 ? (
            <EmptyState icon={CalendarDays} title="No leave requested">
              Requests you make appear here with their decision. Somebody other than you
              decides them, whatever their role.
            </EmptyState>
          ) : leave.map((l) => (
            <div key={l.id} className="flex flex-wrap items-center justify-between gap-3 rounded-lg border p-3">
              <div>
                <p className="font-medium">
                  {leaveTypes.find((t) => t.id === l.leaveTypeId)?.name ?? "Leave"}
                </p>
                <p className="text-sm text-muted-foreground">
                  {l.startsOn} → {l.endsOn} · {l.days} days
                  {l.attachments > 0 && ` · ${l.attachments} attachment${l.attachments === 1 ? "" : "s"}`}
                </p>
                {l.decisionNote && (
                  <p className="text-sm text-muted-foreground">{l.decisionNote}</p>
                )}
              </div>
              <Badge
                variant={
                  l.status === "APPROVED" || l.status === "TAKEN" ? "default"
                  : l.status === "REJECTED" ? "destructive" : "secondary"}
              >
                {l.status.toLowerCase()}
              </Badge>
            </div>
          ))}
        </TabsContent>
      </Tabs>

      <ReadDialog document={reading} onClose={() => setReading(null)} onDone={load} />
      {sitting && (
        <ExamDialog
          course={sitting}
          employeeId={profile.employeeId}
          onClose={() => setSitting(null)}
          onDone={load}
        />
      )}
      <ApplyLeaveDialog
        open={applying}
        profile={profile}
        leaveTypes={leaveTypes}
        onOpenChange={setApplying}
        onDone={load}
      />
    </div>
  );
}

/*
 * Reading a document marks it read.
 *
 * Acknowledgement is a separate, deliberate press. "I opened this" and "I have
 * read and understood this" are different claims, and an inspector asking
 * whether the allergen policy was acknowledged is asking about the second one.
 */
function ReadDialog({ document: doc, onClose, onDone }: {
  document: MyDocument | null;
  onClose: () => void;
  onDone: () => Promise<void>;
}) {
  const [busy, setBusy] = useState(false);

  useEffect(() => {
    if (doc && !doc.readAt) {
      void markDocumentRead(doc.recipientId, false).then(onDone).catch(() => {});
    }
    /* eslint-disable-next-line react-hooks/exhaustive-deps */
  }, [doc?.recipientId]);

  async function open() {
    if (!doc?.filePath) return;
    try {
      const url = await signedFileUrl("staff-documents", doc.filePath);
      window.open(url, "_blank", "noopener,noreferrer");
    } catch (err) {
      toast.error("Could not open the file", {
        description: err instanceof Error ? err.message : String(err),
      });
    }
  }

  async function acknowledge() {
    if (!doc) return;
    setBusy(true);
    try {
      await markDocumentRead(doc.recipientId, true);
      toast.success("Acknowledged");
      onClose();
      await onDone();
    } catch (err) {
      toast.error("Could not record it", {
        description: err instanceof Error ? err.message : String(err),
      });
    } finally { setBusy(false); }
  }

  return (
    <Dialog open={Boolean(doc)} onOpenChange={(v) => { if (!v) onClose(); }}>
      <DialogContent className="sm:max-w-lg">
        <DialogHeader>
          <DialogTitle>{doc?.title}</DialogTitle>
          <DialogDescription>
            {doc && KIND_LABEL[doc.kind]}
            {doc?.publishedAt && ` · ${new Date(doc.publishedAt).toLocaleDateString()}`}
            {doc?.publishedByEmail && ` · from ${doc.publishedByEmail}`}
          </DialogDescription>
        </DialogHeader>
        {doc?.body && <p className="whitespace-pre-wrap text-sm">{doc.body}</p>}
        {doc?.filePath && (
          <Button variant="outline" onClick={() => void open()}>
            <FileText aria-hidden="true" /> Open {doc.fileName ?? "the attachment"}
          </Button>
        )}
        <DialogFooter>
          <Button variant="ghost" onClick={onClose}>Close</Button>
          {doc?.requiresAcknowledgement && !doc.acknowledgedAt && (
            <Button disabled={busy} onClick={() => void acknowledge()}>
              <Check aria-hidden="true" /> I have read and understood this
            </Button>
          )}
        </DialogFooter>
      </DialogContent>
    </Dialog>
  );
}

/*
 * The exam.
 *
 * Marked in the database. The questions arrive from a view that does not carry
 * the answers, so there is nothing in this component to inspect — which is the
 * point, and why the result comes back from the server rather than being
 * worked out here.
 */
function ExamDialog({ course, employeeId, onClose, onDone }: {
  course: MyTraining;
  employeeId: string;
  onClose: () => void;
  onDone: () => Promise<void>;
}) {
  const [questions, setQuestions] = useState<MyExamQuestion[]>([]);
  const [answers, setAnswers] = useState<Record<string, number>>({});
  const [result, setResult] = useState<ExamResult | null>(null);
  const [busy, setBusy] = useState(false);

  useEffect(() => {
    void fetchMyExam(course.courseId).then(setQuestions).catch((err) =>
      toast.error("Could not load the exam", {
        description: err instanceof Error ? err.message : String(err),
      }));
  }, [course.courseId]);

  const answered = Object.keys(answers).length;

  async function submit() {
    setBusy(true);
    try {
      const r = await submitExam(course.courseId, employeeId, answers);
      setResult(r);
      await onDone();
    } catch (err) {
      toast.error("Could not submit", {
        description: err instanceof Error ? err.message : String(err),
      });
    } finally { setBusy(false); }
  }

  return (
    <Dialog open onOpenChange={(v) => { if (!v) onClose(); }}>
      <DialogContent className="max-h-[85vh] overflow-y-auto sm:max-w-lg">
        <DialogHeader>
          <DialogTitle>{course.courseTitle}</DialogTitle>
          <DialogDescription>
            {result
              ? "Your result has been recorded and sent to HR and your manager."
              : `${questions.length} questions. The pass mark is 80%.`}
          </DialogDescription>
        </DialogHeader>

        {result ? (
          <div className="space-y-3 py-4 text-center">
            <p className={`text-4xl font-semibold ${result.passed ? "text-status-success" : "text-status-danger"}`}>
              {result.score}%
            </p>
            <p className="text-sm">
              {result.correct} of {result.total} correct —{" "}
              {result.passed ? "passed" : "not passed"}
            </p>
            {!result.passed && (
              <p className="text-sm text-muted-foreground">
                Speak to your manager about sitting it again.
              </p>
            )}
          </div>
        ) : (
          <div className="space-y-5">
            {questions.map((q, i) => (
              <fieldset key={q.id} className="space-y-2">
                <legend className="text-sm font-medium">
                  {i + 1}. {q.prompt}
                </legend>
                {(q.options ?? []).map((option, index) => (
                  <label
                    key={option}
                    className={`flex cursor-pointer items-center gap-2 rounded-lg border p-2 text-sm ${
                      answers[q.id] === index ? "border-primary bg-primary/5" : "border-border"
                    }`}
                  >
                    <input
                      type="radio"
                      name={q.id}
                      checked={answers[q.id] === index}
                      onChange={() => setAnswers((a) => ({ ...a, [q.id]: index }))}
                    />
                    {option}
                  </label>
                ))}
              </fieldset>
            ))}
          </div>
        )}

        <DialogFooter>
          <Button variant="ghost" onClick={onClose}>
            {result ? "Close" : "Cancel"}
          </Button>
          {!result && (
            <Button
              disabled={busy || answered < questions.length || questions.length === 0}
              onClick={() => void submit()}
            >
              {answered < questions.length
                ? `${questions.length - answered} left`
                : "Submit"}
            </Button>
          )}
        </DialogFooter>
      </DialogContent>
    </Dialog>
  );
}

function ApplyLeaveDialog({ open, profile, leaveTypes, onOpenChange, onDone }: {
  open: boolean;
  profile: MyProfile;
  leaveTypes: LeaveType[];
  onOpenChange: (v: boolean) => void;
  onDone: () => Promise<void>;
}) {
  const [leaveTypeId, setLeaveTypeId] = useState("");
  const [startsOn, setStartsOn] = useState("");
  const [endsOn, setEndsOn] = useState("");
  const [note, setNote] = useState("");
  const [sickNote, setSickNote] = useState<File | null>(null);
  const [busy, setBusy] = useState(false);

  const isSick = leaveTypes.find((t) => t.id === leaveTypeId)?.code === "SICK";

  // Inclusive of both ends: a day off on Monday to Monday is one day, not zero.
  const days = useMemo(() => {
    if (!startsOn || !endsOn) return 0;
    const from = new Date(startsOn);
    const to = new Date(endsOn);
    if (to < from) return 0;
    return Math.round((to.getTime() - from.getTime()) / 86400000) + 1;
  }, [startsOn, endsOn]);

  async function submit() {
    setBusy(true);
    try {
      await requestLeave({
        employeeId: profile.employeeId,
        orgId: profile.orgId,
        leaveTypeId,
        startsOn,
        endsOn,
        days,
        note: note.trim() || null,
        sickNote,
      });
      toast.success("Applied", { description: "Your manager decides it." });
      onOpenChange(false);
      setStartsOn(""); setEndsOn(""); setNote(""); setSickNote(null);
      await onDone();
    } catch (err) {
      toast.error("Could not apply", {
        description: err instanceof Error ? err.message : String(err),
      });
    } finally { setBusy(false); }
  }

  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="sm:max-w-md">
        <DialogHeader>
          <DialogTitle>Apply for leave</DialogTitle>
          <DialogDescription>
            This goes to your manager. You will see the decision here.
          </DialogDescription>
        </DialogHeader>
        <div className="space-y-4">
          <div className="space-y-1">
            <Label>Type</Label>
            <Select value={leaveTypeId} onValueChange={(v) => setLeaveTypeId(v ?? "")}>
              <SelectTrigger className="w-full" aria-label="Leave type">
                {/* The value is an id, so the trigger has to be told how to
                    name it — otherwise it renders the raw UUID. */}
                <SelectValue placeholder="Choose">
                  {(v: unknown) =>
                    leaveTypes.find((t) => t.id === v)?.name ?? "Choose"}
                </SelectValue>
              </SelectTrigger>
              <SelectContent>
                {leaveTypes.map((t) => (
                  <SelectItem key={t.id} value={t.id}>{t.name}</SelectItem>
                ))}
              </SelectContent>
            </Select>
          </div>
          <div className="grid grid-cols-2 gap-3">
            <div className="space-y-1">
              <Label htmlFor="leave-from">From</Label>
              <Input id="leave-from" type="date" value={startsOn}
                onChange={(e) => setStartsOn(e.target.value)} />
            </div>
            <div className="space-y-1">
              <Label htmlFor="leave-to">To</Label>
              <Input id="leave-to" type="date" value={endsOn}
                onChange={(e) => setEndsOn(e.target.value)} />
            </div>
          </div>
          {days > 0 && (
            <p className="text-sm text-muted-foreground">{days} days.</p>
          )}
          {isSick && (
            <div className="space-y-1">
              <Label htmlFor="sick-note">Doctor's note</Label>
              <Input
                id="sick-note"
                type="file"
                accept="image/jpeg,image/png,image/heic,image/webp,application/pdf,capture=environment"
                onChange={(e) => setSickNote(e.target.files?.[0] ?? null)}
              />
              <p className="text-xs text-muted-foreground">
                A photograph is fine. Only you and HR can see it — not your
                colleagues.
              </p>
            </div>
          )}
          <div className="space-y-1">
            <Label htmlFor="leave-note">Note</Label>
            <Textarea id="leave-note" rows={2} value={note}
              onChange={(e) => setNote(e.target.value)} />
          </div>
        </div>
        <DialogFooter>
          <Button variant="ghost" onClick={() => onOpenChange(false)}>Cancel</Button>
          <Button
            disabled={busy || !leaveTypeId || days <= 0}
            onClick={() => void submit()}
          >
            Apply
          </Button>
        </DialogFooter>
      </DialogContent>
    </Dialog>
  );
}
