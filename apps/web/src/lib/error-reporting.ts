// ---------------------------------------------------------------------------
// Where a crash goes — P0.4/P0.5 of docs/IMPLEMENTATION_CHECKLIST.md
// ---------------------------------------------------------------------------
// One function every crash passes through: the error boundary, uncaught
// errors and unhandled promise rejections. Today it writes to the console and
// keeps the last few in memory for the fallback screen. An error-reporting
// provider is not chosen yet (that is the owner's decision); when it is, it
// plugs in here and nowhere else, behind its own environment variable, so a
// build without one sends nothing anywhere.
//
// What leaves this function must never carry the venue's figures or people:
// `scrub` drops email addresses, long digit runs (prices, phone numbers,
// account numbers) and bearer tokens before anything is kept or sent.
// ---------------------------------------------------------------------------

export interface CrashReport {
  at: string;
  message: string;
  where: string;
}

const kept: CrashReport[] = [];
const MAX_KEPT = 5;

export function scrub(text: string): string {
  return text
    .replace(/[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}/gi, "[email]")
    .replace(/\b(?:bearer|eyJ)[A-Za-z0-9._-]{10,}/gi, "[token]")
    .replace(/\d[\d.,]{5,}\d/g, "[number]");
}

export function reportError(error: unknown, where: string): CrashReport {
  const raw = error instanceof Error ? error.message : String(error);
  const report: CrashReport = {
    at: new Date().toISOString(),
    message: scrub(raw).slice(0, 500),
    where: scrub(where).slice(0, 200),
  };
  kept.unshift(report);
  kept.length = Math.min(kept.length, MAX_KEPT);
  console.error(`[ccos] ${report.where}: ${report.message}`);
  return report;
}

export function recentCrashes(): readonly CrashReport[] {
  return kept;
}

let installed = false;
/** Catch what no boundary sees: errors in handlers, timers and promises. */
export function installGlobalErrorHandlers(): void {
  if (installed || typeof window === "undefined") return;
  installed = true;
  window.addEventListener("error", (e) => reportError(e.error ?? e.message, "window"));
  window.addEventListener("unhandledrejection", (e) => reportError(e.reason, "promise"));
}
