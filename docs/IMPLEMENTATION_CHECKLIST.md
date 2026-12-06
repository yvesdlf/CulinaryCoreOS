# Implementation checklist — P0 to P7

The working list for the implementation programme: safe first deployment,
then accounting, POS, reservations, rooms, HR, purchasing and the operations
around them. **Resume from the first unchecked item.** At the end of each
session, update this file and `docs/PROGRESS.md`.

An item is ticked only when all of these are true:

- it works through the UI and the supported data path;
- permissions and business rules are enforced in the database;
- tests cover success, failure, permissions, tenant isolation, retries and
  idempotency where they apply, and edge cases;
- typecheck, lint, unit, database, browser and production-build checks pass,
  or the gap is written down;
- this file and the docs match what the code does;
- provider setup is kept apart from code readiness. There is no "connected"
  state until a real provider is configured.

Each ticked item records **files changed, checks run and results**.

**Hard limits.**

- Never invent provider behaviour, credentials, test results or deployments.
  Re-read the vendor docs before writing an adapter.
- No deploying, no real supplier orders, no candidate personal data sent
  anywhere, no payments and no production data changes without explicit
  authorisation.
- Secrets stay out of source control and logs.

Baseline: audited 2026-12-06 against `main` (migrations up to 0140, with
0141–0142 in #36). "Exists" lists what the audit found in the code. It is
evidence for where to start, not a tick.

---

## P0 — Safe first deployment

Exists:

- `vercel.json`: SPA rewrite, CSP, HSTS and the other security headers,
  immutable assets, and the `apps/web/dist` output.
- A production build fails without `VITE_SUPABASE_URL` and the anon key
  (`vite.config.ts`). CI asserts this.
- Only those two `VITE_*` variables reach the browser. The AI key is a
  function secret.
- Staging project `culinarycoreos-staging` is migrated to 0140.
- Audit trails: field audit (0126), approval, takings, work-order, room-state
  and request events.

- [x] **P0.1 DEPLOY.md is true.** Rewrite the stale parts:
  - *Done 2026-12-06:* DEPLOY.md now has §0, a first production deploy in order; says what was run against staging and what was not (the database suite has no recorded run after 0123; the smoke script needs a deployment); and §6 Operations is rewritten. The Vercel steps remain for P0.8.
  - "nothing about the Supabase side exists yet" is no longer true;
  - say what staging is and how it was seeded;
  - give the exact production order: project, migrations, auth settings,
    catalogue bootstrap, first owner, Vercel variables, smoke test.
  - *Done when:* a person who has not seen this repo could follow it, and
    every command in it has been run against staging.
- [x] **P0.2 Readiness sheet.** A table naming every dashboard setting and
  - *Done 2026-12-06:* `docs/DEPLOY_READINESS.md`: Vercel, Supabase, function and database secrets, by name only, each with where it is set, who sets it, and how to check it.
  secret, saying where each is set and who sets it. It holds names only,
  never values. Covers:
  - Supabase auth: Confirm email, site URL, redirect URLs, SMTP;
  - Vercel environment variables, per environment;
  - function secrets;
  - the message-channel secrets.
- [x] **P0.3 Preview builds cannot pass mock data off as live.** A preview
  - *Done 2026-12-06:* `MockDataBanner` already existed (the audit missed it) and is on every screen without a database. Now tested: `mock-data-banner.test.ts` covers silent with a database and an alert without one, and the smoke test asserts it is absent on a deployment.
  without a database falls back to the mock catalogue. Either refuse it like
  production does, or show an unmissable "demo data" banner.
  - *Test:* a unit or browser test that fails if the fallback renders without
    the banner.
- [x] **P0.4 Error boundary.** No React error boundary exists. A crash should
  - *Done 2026-12-06:* App-level and per-page `ErrorBoundary`, the page one keyed on the route. Tested in `error-boundary.test.ts`. Not crash-tested in a browser: there is no safe way to make a shipped page throw on demand.
  show a recoverable screen, not a blank page.
  - *Test:* a component that throws renders the fallback.
- [ ] **P0.5 Error reporting.** *Code side done 2026-12-06:* every crash goes
  through `lib/error-reporting.ts`, which scrubs it first and is tested. The
  provider is still the owner's choice. None is configured. Choose a provider: the
  vendor docs must be read first, and the choice is the owner's.
  - Wire it behind an env var that is off by default.
  - Scrub PII: no recipe costs, staff names or emails in payloads.
  - *Blocked on:* the provider decision and account.
- [x] **P0.6 Backups and restore.** Write the plan tier needed for PITR and a
  - *Done 2026-12-06:* `docs/RUNBOOK_BACKUPS.md`. A dump of staging was restored into a scratch database with every row count identical; the log is in the runbook. The platform backup tier is still to be recorded by the owner.
  restore runbook. Rehearse the restore once on staging and record the
  result here.
- [x] **P0.7 Migration gate in CI.** CI already rebuilds the schema from empty
  - *Done 2026-12-06:* Documented as a manual step (DEPLOY.md §0 step 3 and §6). No CI credential for staging was approved.
  and runs the database suite. Add a check that `supabase db push --dry-run`
  against staging lists only the expected migrations. Do this only if a
  read-only CI credential is approved; otherwise document the manual step.
- [ ] **P0.8 Vercel production variables.** `VITE_SUPABASE_URL` and the anon
  key for production.
  - *Blocked on:* Vercel CLI login, or the owner setting them in the
    dashboard.
- [ ] **P0.9 First-deploy smoke test.** A scripted check run against the
  - *Done 2026-12-06:* `apps/web/scripts/smoke-deployed.sh` and five checks in `production-smoke.spec.ts`, which CI runs on every pull request. Passed against the local production build. A Vercel preview needs the protection-bypass secret; the script says so and exits 2. Still open: the first run against a real deployment (DEPLOY.md §0 step 8), which waits on P0.8.
  deployed URL:
  - sign-in page loads under the CSP;
  - SPA deep link works;
  - no mock data;
  - an anonymous REST call is refused.

## P1 — Accounting and accounts payable

Exists:

- Supplier invoices and lines, with three-way matching (0022,
  `engine/invoice-matching.ts`).
- Credit notes (0095), accounting periods and close (0098), budgets, cost
  centres, exchange rates (0099).
- Invoices stop at "approved for payment".
- AP ageing by supplier and bucket already existed (`ap_aging`,
  `ap_by_supplier`, 0098); P1.2 corrected it rather than adding it.

- [x] **P1.1 Decision: ledger or export.** CCOS is an operations system that
  exports to an accounting system unless the specs demand a general ledger.
  Record the decision in `docs/DECISIONS.md`.
  - *Done:* export, not a ledger; accounts aligned to USALI. DECISIONS.md,
    2026-12-06 entry.
- [x] **P1.2 AP ageing.** A view and report of what is owed, by supplier and
  by age bucket. It is REVENUE- or PURCHASING-gated and venue-scoped.
  - *Tests:* the bucket edges, credit notes netted, closed periods, and
    another venue's invoices invisible.
  - *Done:* 0144 ages by the venue's own day, not the server's, and revokes
    signed-out access. Test 83 (bucket edges, other venue, staff, anon).
    Known limit: the test cannot separate the two days while they coincide.
- [x] **P1.3 GL mapping.** Map categories, cost centres and tax codes to
  account codes, per venue.
  - *Tests:* an unmapped line blocks export with a named reason.
  - *Done:* 0145 `ledger_accounts`, `account_mappings` (product category,
    default expense, tax rate, payables), `invoice_posting_lines` names the
    missing account per line. Purchasing → Accounting tab. Test 84.
- [x] **P1.4 Export preview and batch.** Choose approved invoices, preview the
  journal, then export.
  - A batch is idempotent: the same invoice can never be exported twice.
  - Every batch is kept in a history.
  - *Tests:* a double export is refused; a partial failure retries only what
    failed.
  - *Done:* 0145 `create_accounting_export` refuses an invoice already in a
    live export; `record_export_result` marks posted or failed (with a
    reason); only a failed item can be exported again, and the failed attempt
    is kept. Journal preview balances; CSV download. Test 84 (23 checks),
    "accounting export" browser test.
- [ ] **P1.5 One provider adapter (Xero or QuickBooks)** behind an isolated
  boundary, in a function rather than the browser.
  - *Blocked on:* choosing the provider, a sandbox account and the vendor
    docs.
- Out of scope until a payment provider and its security design are
  approved: bank credentials and moving money.

## P2 — POS

Exists:

- Dish-level sales periods and lines with CSV upload matched to till codes
  (0018, 0092, 0093). Selling a dish draws down stock.
- Daily takings by outlet and channel (0065), with a `source` column that
  defaults to MANUAL.
- Both feed the reports already: stock draw-down (0092), variance (0097),
  sales by source, day and pace (0139, 0141, 0142) read these tables.

- [x] **P2.1 Canonical import contract.** One documented shape covering:
  - sales, tenders, tax, discounts, voids and refunds;
  - menu items, covers, outlet and business date.
  - Validate it in the database.
  - *Tests:* each field's edge cases, and a refund that crosses a day.
  - *Done, narrowed:* `docs/POS_IMPORT_CONTRACT.md`. Takings per business
    date, outlet and channel (gross, covers, commission; refunds are negative
    lines on the day given) and items per dish per period. Tenders, tax
    split, discounts and voids are left in the till: nothing downstream uses
    them, and the contract says so. `import_takings` (0146) validates every
    row first. Test 85.
- [x] **P2.2 Import batches.** A batch table with a source and a
  content-hash idempotency key. Re-importing the same file changes nothing.
  - *Tests:* a duplicate file, an overlapping date range, and a partial file.
  - *Done:* `pos_import_batches` keyed on a SHA-256 of the rows; refused files
    kept. Same file twice: refused, nothing changes. Overlap: a newer file
    replaces days a file wrote; a hand-typed day is never overwritten. One bad
    row refuses the whole file. Items: `sales_periods.content_hash`. Test 85,
    "takings file import" browser test, `takings-file.test.ts`.
- [x] **P2.3 Constrain `daily_takings.source`** to known values (MANUAL,
  FILE, POS, SAMPLE).
  - *Done:* `daily_takings_source_known` (0146). The Record a day form now
    writes MANUAL explicitly, so a correction over an imported day is kept.
- [x] **P2.4 Wire the contract into the downstream features,** only where the
  data supports it:
  - menu engineering;
  - theoretical usage;
  - demand planning;
  - the Simphony-plan reports.
  - A scheduled file import is never labelled "real-time".
  - *Done:* imports land in `daily_takings` and `sales_lines`, the tables
    every listed feature already reads; no new path. Source is FILE, and no
    screen says real-time (checked by search).
- [ ] **P2.5 A live adapter** (Simphony or Lightspeed).
  - *Blocked on:* vendor API access and docs.

## P3 — SevenRooms

Exists: nothing. 0056 states plainly that there is no reservation or guest
concept.

- [x] **P3.1 Confirm what the partnership permits.** Read
  api-docs.sevenrooms.com and the integrations page, and write down what is
  allowed. No scraping, and no API inferred from screenshots.
  - *Done:* `docs/SEVENROOMS.md`. Access is by partner application. Every
    resource, field, auth flow, webhook, rate limit and data term is behind
    the partner login, so nothing public defines what may be built.
- [ ] **P3.2 Schema.** Guests, reservations, covers, visits and POS-linked
  spend.
  - *Blocked on:* P3.1 found no public data shape. A guest (PII) schema built
    on a guess would have to be redone, so this waits for the partner docs.
  - Guest data is PII: plan for privacy-action coverage (0080/0088) and
    erasure.
- [ ] **P3.3 Adapter.**
  - *Blocked on:* P3.1 and partner credentials.
- It is not a room-status source. That belongs to a PMS (P4).

## P4 — Housekeeping and maintenance

Exists:

- Maintenance: assets, plans, work orders, meters (0055).
- Housekeeping: rooms, state events, tasks, inspections, lost property
  (0056).
- Unchecked-room follow-ups (0132, 0133).
- Tests 02 and 03.

- [ ] **P4.1 Name the room-status source of truth.** Occupancy today is
  recorded, not known. Decide which PMS, and whether manual entry stays the
  fallback.
- [x] **P4.2 Database enforces the room-release rules.** A failed inspection
  or an open safety issue blocks release.
  - Audit what is already enforced versus what only the screen enforces.
  - Add tests that fail if the control is removed.
  - *Done:* Already in the database (0056, test 03):
    - an open EMERGENCY or HIGH job blocks CLEAN and INSPECTED;
    - an attendant cannot inspect their own room;
    - a failed inspection needs findings and sends the room to DIRTY.

    Only the screen held one rule: INSPECTED ("may be sold") could be set
    by one direct update with no inspection, even after a failed one. 0147
    makes a passing inspection the only way to INSPECTED. Test 86, 9 checks;
    3 fail with the trigger dropped.
- [ ] **P4.3 PMS adapter.**
  - *Blocked on:* P4.1 and vendor access.

## P5 — HR

Exists:

- Rota, shifts, time entries and corrections, availability and swaps,
  templates (0026, 0043, 0101).
- A forgotten clock-out counts as a short day (0140).
- Pay rates and payroll runs that cannot pay twice (0064, 0114, 0137).
- Leave (0112), cases (0034, 0086, 0133), training, reviews, contracts,
  onboarding and offboarding.
- Hiring requests (0036).

- [x] **P5.1 Scheduling gaps.** List them against DOC1 and close them,
  each with tests.
  - *Done:* `docs/WORKFORCE_GAPS.md`. 0148 fixes three gaps (test 87):
    - availability was compared in UTC, not the venue's hours;
    - staff can now take a published open shift from the portal, under the
      usual assignment rules, and managers are told;
    - swaps now notify, as leave already did.

    The rota also flags hours over contract (`engine/scheduling.ts`, unit
    tests). Still open: demand-aware hours, which need the owner's
    covers-per-labour-hour standard.
- [x] **P5.2 Recruitment pipeline:** requisition → candidate → interview →
  offer → onboarding → employee.
  - Candidate data is PII, with retention and erasure.
  - **Screening stays human-reviewed. No automatic hiring or rejection.**
  - *Tests:* stage transitions, permissions, erasure, and tenant isolation.
  - *Done:* 0149, test 88 (25 checks).
    - Candidates, interviews and offers sit under an approved hiring request,
      gated on People.
    - Every stage change needs a signed-in person. A rejection needs a reason.
      Hiring happens only through `hire_candidate`, which creates the
      employee, clears the candidate's personal data and fills the request
      once its headcount is met.
    - Rejected or withdrawn candidates are kept for 6 months, then listed in
      `candidates_to_erase`. `erase_candidate` is owner-only and logged as
      ERASE_CANDIDATE.
    - UI: the "Candidates" dialog in Administration, from an approved request.
    - The 6 months is a placeholder for the owner's retention policy.
- [ ] **P5.3 Teamtailor.** Only through documented, authorised flows. Real CV
  data is never used in tests.
  - *Blocked on:* partner docs and access.

## P6 — Purchasing

Exists:

- Requisitions, approvals and purchase orders, with server-side thresholds
  read from `approval_policies` and no self-approval (0021, 0054, 0085).
- Receipts, RFQs, contracts and prices, returns, supplier scorecard and
  vendor portal.
- The outbox worker (0070).

- [x] **P6.1 Real thresholds.** The seeded approval limits are placeholders.
  Make them visibly so in Settings until the owner sets them.
  - *Done:* 0150, test 89 (9 checks).
    - A limit records who set it and when. Seeded values have neither.
    - Settings warns that the limits are placeholders until a person edits
      one or presses "Keep these values as ours" (`confirm_approval_policies`).
    - `approval-limits-card.tsx`.
    - The real limits are still the owner's to enter.
- [x] **P6.2 Sending orders.** Marking a PO "ordered" transmits nothing
  today. Route it through the outbox with:
  - an acknowledgement and retries;
  - evidence of what was sent;
  - the live send visibly disabled until a channel is configured.
  - *Tests:* idempotent send, and a refused send without approval.
  - *Done:* 0151, test 90 (11 checks).
    - An order reaches ORDERED only when it has its own APPROVED approval, or
      was raised from an approved requisition and costs no more than it.
      Otherwise it is refused with what to do next.
    - Setting ORDERED again sends nothing.
    - `order_send_evidence` shows, per channel, what was queued, sent or
      skipped. With no channel configured, "Send to supplier" says nothing was
      sent and to send the order yourself.
    - Purchasing: "Approve order" and "Send to supplier" replace "Mark
      ordered".
    - Found and fixed: an approval made from the app carried no venue, so the
      rules refused every one. The tests had always supplied it.
- [ ] **P6.3 Invoice extraction.** Extracted fields go through a mandatory
  human confirmation step before they become an invoice.
  - *Blocked on:* choosing an extraction service. `ai-proxy` exists as the
    boundary.

## P7 — Notifications, reporting, demo, integration operations

Exists:

- Outbox with claim-before-send, five attempts then FAILED, backoff, quiet
  hours and dedup (0031, 0069, 0070).
- Per-person notification preferences (0105).
- Reports with CSV, PDF, Word and Excel export.
- Seed, sample and purge scripts.

- [x] **P7.1 Dead letters.** FAILED deliveries surface in an admin view with
  the last error and a retry.
  - *Tests:* a retry is idempotent, and another venue's failures are
    invisible.
  - *Done:* 0152, test 91 (11 checks).
    - `failed_deliveries` lists each failure with its channel, address,
      attempts, last error and what it was about.
    - `retry_delivery` puts it back in the queue once, for someone who may
      change Messaging. The record keeps who retried and the old error.
    - UI: Settings → Messaging → "Messages that failed", with a Retry button.
      Browser-checked.
- [ ] **P7.2 Delivery receipts.** An inbound handler for provider receipts,
  matched on the stored provider id.
  - *Blocked on:* the channel provider (Meta / WhatsApp or email).
- [x] **P7.3 Scheduled reports.** A schedule table, a renderer, and delivery
  through the outbox.
  - *Blocked on:* the same channel keys as P7.2 for delivery. The schedule
    and render can be built first.
  - *Done:* 0155, test 94 (21 checks, mutation-checked).
    - `report_schedules` (daily, weekly or monthly, at an hour in the venue's
      time) and `report_runs`, which keep each CSV.
    - pg_cron runs `run_due_report_schedules` every 15 minutes.
    - A run renders as the person who scheduled it, through the same gates
      as the screen. If they have left the venue, the run is skipped and the
      schedule switched off.
    - The CSV carries the venue, period, author and caveats.
    - Each run raises REPORT_READY through the outbox. In the app it arrives
      now; email and WhatsApp wait on P7.2's keys.
    - UI: Reports → Schedules: add, switch off, delete, download a run.
      Browser-checked end to end.
    - Profit by outlet and labour against revenue for now. More reports are
      a renderer branch each.
- [x] **P7.4 Demo data is marked and resettable.** Rows are flagged
  fictional, the UI says so, and there is one reset action. Purging must
  never touch real rows.
  - *Done:* 0153, test 92 (11 checks).
    - Invented rows were already marked `source = 'SAMPLE'` by the seeds.
      Now `organizations.is_demo` marks a venue whose every figure is
      invented. Only the seed sets it: nobody signed in can switch it.
    - Every screen of a demo venue says so (`demo-venue-banner.tsx`).
    - Settings → Venue → "Sample data" counts the invented rows. An owner
      removes them in one action (`remove_sample_data`).
    - The removal selects on the SAMPLE mark and the venue only. Rows a
      person entered or a till file brought in are tested to survive, and so
      are another venue's samples.
    - Rebuilding the demo venue from scratch stays
      `supabase/seed_local_demo.sh`, which refuses any database not on this
      machine.
- [x] **P7.5 Integrations admin view.** One screen showing, for each
  integration, its state, last sync, errors and mappings. **Never secrets.**
  "Not configured" is a state, not an error.
  - *Done:* 0154, test 93 (8 checks).
    - Settings → Integrations, for owners and admins (`integration_status`).
    - Shows the message channels, the accounting export file and till file
      import. Each has a state (Working, Failing, Not configured), its last
      activity, errors with the last one in words, and what is set up
      (mappings, and whether a provider key is stored).
    - The six integrations not built yet show "Waiting on provider".
    - A stored key placed in a channel's config is tested not to appear.
    - Browser-checked.

---

## Session log

| Date | Items | Files | Checks | Result |
|---|---|---|---|---|
| 2026-12-06 | Checklist written from an audit of `main` | this file | — | baseline |
| 2026-12-06 | P0.1–P0.4, P0.6, P0.7; P0.5 and P0.9 code side | `DEPLOY.md`, `docs/DEPLOY_READINESS.md`, `docs/RUNBOOK_BACKUPS.md`, `lib/error-reporting.ts`, `components/layout/error-boundary.tsx`, `main.tsx`, `app-shell.tsx`, three unit test files, `production-smoke.spec.ts`, `scripts/smoke-deployed.sh`, `playwright.config.ts`, `ci.yml` | typecheck; lint 0 errors; 721 unit tests; build; smoke 5/5 on the local production build; staging restore rehearsal | P0 left: P0.5 provider, P0.8 Vercel variables, P0.9 first deployed run, all waiting on the owner |
| 2026-12-06 | P1.1–P1.4, P2.1–P2.4 | 0144–0146; tests 83–85; `DECISIONS.md`, `POS_IMPORT_CONTRACT.md`; `accounting.ts`, `accounting-tab.tsx`, `purchasing.tsx`; `takings-file.ts` (+test), `takings-tab.tsx`, `menu-engineering.tsx`, `inventory.ts`, `purchasing.ts`; two browser tests | DB suite all passing; typecheck; lint 0 errors; 726 unit tests; build; both browser tests | P1.5 and P2.5 waiting on the owner's provider and vendor |
| 2026-12-06 | P3.1, P4.2, P5.1 | `SEVENROOMS.md`, `WORKFORCE_GAPS.md`; 0147, 0148; tests 86, 87; `engine/scheduling.ts` (+test), `rota-tabs.tsx`, `people.ts`, `portal.tsx` | DB suite 1773 passing; lint 0 errors; 728 unit tests; build; keyboard suite 14/14 | P3.2/P3.3 wait on SevenRooms partner access; demand-aware rota waits on the owner's labour standard |
| 2026-12-06 | P5.2, P6.1, P6.2, P7.1, P7.4, P7.5 | 0149–0154; tests 88–93; `sample-data.ts`, `demo-venue-banner.tsx`, `sample-data-card.tsx`, `integrations-tab.tsx`; test 51 raises its sent order as an import; `recruitment.ts`, `candidates-dialog.tsx`, `administration.tsx`; `approval-limits-card.tsx`, `settings.tsx`; `purchasing.ts`, `purchasing.tsx`; test 84 isolation fix | DB suite all passing; lint 0 errors; 728 unit tests; build; browser suites 63/63 | P5.2 retention period and P6.1 limits are the owner's values |
| 2026-12-06 | P7.3 | 0155; test 94; `report-schedules.ts`, `report-schedules-dialog.tsx`, `reports.tsx` | test 94 21/21; mutation check; typecheck; lint 0 errors; browser end to end | Email or WhatsApp delivery waits on P7.2 |
