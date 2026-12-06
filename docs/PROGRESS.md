# Progress Tracker

> **How to read this file.** An item is ticked only where the behaviour has
> been exercised — in the browser against the real catalogue, or by a test that
> runs in CI. Anything partial says so. Claims made before 2026-08-01 were
> one-time checks on one laptop while CI was red; everything since is
> machine-checked on every push.

**Head:** `632035c` · 117 migrations · 643 unit tests · 1.307 database controls
· 6 browser spec files · 155 tables / 513 policies / 270 functions / 409
triggers / 83 views / 19 sections, rebuilt from empty on 2026-10-25.
Typecheck, lint, build, 643 unit tests, 1.307 database controls and 139
browser checks all green the same day. 65.609 lines of TypeScript under
`apps/web/src`, 31.866 of SQL in migrations.

> **These figures were re-measured on 2026-10-25, not edited.** The block
> above had said 75 migrations and 579 controls since 4 October — accurate on
> the day it was written and wrong by nearly half within three weeks. Counts
> in a document are a liability unless something re-reads them; the commands
> that produce every number here are in `AGENTS.md` and take under two
> minutes to re-run.

> **Stages 1 and 2 of `PLAN.md` are complete.** Stage 1 merged the two
> department lists into one tree (0058), gave permissions a unit axis (0062),
> turned Part C's add-a-department claim into a test and a form (0063 plus
> `12_department_contract.sql`), and split the 5.260-line `repository.ts` into
> six modules behind a barrel. Stage 2 added production records (0060), media
> (0059), pay rates (0064) and daily takings (0065). The control suite went
> from 98 checks to 579 over the same work.
>
> **Stages 3 and 4 are complete as well, bar two things that need accounts.**
> Stage 3 built the shared front door every department raises requests through
> (0066, 0067), escalation up the department tree (0068), a scheduler — which
> three earlier migrations had each said did not exist (0069) — the outbox
> worker (0070) and shift handover (0071). Stage 4 scoped hygiene per
> department and made a failed check open a request by itself (0072), added
> profit per department and an accounting export (0073), the role-less overview
> screen (0074) and bar pour cost (0075).
>
> **What those two stages do not include, said plainly.** No message has
> reached anybody's inbox: the outbox worker is built and tested, and the last
> hop needs a provider account the platform does not have. Nothing has been
> proved against a live WhatsApp or assistant account for the same reason.
> Supplier payments are not built, so a venue cannot answer "what do we owe"
> here. All three are asserted as gaps in the control suite, so the day any of
> them is built the suite fails and this paragraph has to change.
>
> Every migration in both runs was verified on a rebuild from empty, with its
> new rules falsified by hand, before it was merged. That found four things
> nothing else would have: 0060 silently dropped `seed_media_defaults` when it
> rewrote the organisation seeder — a new venue got no retention policy, so
> every photograph it took was kept forever; the production screen never named
> a lot, so the forward step of Article 18 came back empty for every lot in the
> venue; the database did not refuse food past its use-by date although
> PROGRESS.md and the traceability screen both said it did; and 0065 turned
> Administration scopable by business unit, which would have let somebody
> holding it for one department grant themselves anything in any other.

> The function count was recorded here as 118 for a fortnight and measured 120
> on a rebuild. No migration changed in between, so the figure was simply
> wrong when it was written. `DEPLOY.md` had the same shape of error in it,
> claiming 36 tables and 126 policies against an actual 98 and 373. Every
> figure in the paragraph above was measured on the day it was written, by
> rebuilding from empty and counting.

> **The database controls are tested, and now in CI.** `supabase/tests/` holds
> 1.307 checks in 58 files, run against a schema rebuilt from empty. They
> covered fourteen areas when this was written and now cover costing,
> allergens, traceability and the portal as well — the four the next
> paragraph used to list as missing. Proved to go red: dropping the
> work-order assignment trigger fails four of them. The CI step that calls them
> landed separately from the suite itself, because the token in use had no
> `workflow` scope and GitHub refuses a push that touches
> `.github/workflows` — so for one commit the suite was one command rather than
> automatic, which is most of the value and not all of it. Until 2026-09-20
> every "proved in SQL" claim in this file had been proved once, by hand, in a
> scratch file nobody kept.

> **The desktop baselines are current; the iPad ones are not.** The desktop
> project is 54 passes with no failures. The iPad project is 36 passes and 16
> failures, every one a screenshot comparison in `visual.spec.ts` — those
> baselines were last updated on 2026-08-02 and WebKit renders them anyway. The
> visual suite is excluded from CI on the grounds that macOS-rendered snapshots
> will not match Linux, which is true and also means the only check on them is
> a person remembering to run it. CI runs the axe, keyboard and screen-reader
> files on Chromium.
>
> The suite also used to leave its own fixtures in the seeded venue, so running
> the database controls before the browser tests turned seven desktop
> screenshots red — the screenshots were right and the database was dirty, and
> the suite that dirtied it reported 254 checks all passing on its way out.
> `_teardown.sql` now runs at both ends of a run, including after a failure.

> **CI is green, and now readable.** `gh` is authenticated and this working
> copy had simply lost its `origin`; it was re-pointed at
> `github.com/yvesdlf/CulinaryCoreOS` on 2026-09-19. The work sits on open
> PR #1, where CI has in fact been running all along — 58 runs, and a success
> on every one of the nine commits from `43bd350` through `626bc24`, the last
> on 2026-08-11. The caveat this replaces said no run had been read since
> `ec2c054`; the runs existed, nobody was looking at them.
>
> Note the workflow only fires on `pull_request` and on pushes to `main`, so
> a commit pushed to a branch with no PR open is not checked by anything.
>
> **`main` has caught up.** The seventeen commits that sat on a side branch
> were merged through pull requests across 2026-09-20, and five more branches
> have landed the same way since. `main` is `f504b51`, 110 commits, and is now
> the line this file describes rather than one well behind it.

## Where the app stands

CulinaryCoreOS is a working hospitality platform, no longer only a costing
tool. It holds the full ingredient chain (ingredients -> preparations ->
dishes), costs it to five decimal places, cascades a price change through
everything built on it, declares allergens, enforces a recipe approval
workflow, and produces the printed sheets a kitchen uses.

Around that now sit: stock with counts and an append-only ledger; procurement
end to end from requisition to three-way invoice matching; a vendor portal with
sealed-bid RFQs; HACCP control sheets a venue can upload its own version of;
Human Resources with rota, leave, training and exams; a staff portal every
employee signs in to; and an administration page where per-section access is
granted and the protected numbers are set.

The line the whole system is built on: **every control is enforced in the
database and proved by SQL that tries to break it.** See `AGENTS.md`. Since
2026-09-20 ninety-eight of those proofs run on every push rather than having
been run once by hand, which is the difference between a control and a claim
about a control.

Since then: every purchasing document carries one reference number for its
whole life — REQ becomes PR becomes PO becomes GRN becomes INV, allocated by
the database rather than computed in a browser; an AI assistant runs on every
page against the user's own API key; and Human Resources has the data model
and the home screen for staff self-service.

Two new sections now sit beside the kitchen ones: **Maintenance** — assets,
planned maintenance, work orders and utility meters — and **Housekeeping** —
the room board, assignment sheets, inspections and lost property. Both are
wired to HR for who may be sent, to Purchasing for what they order, and to
each other for whether a room may be sold.

Most recently the work has been on the things that make it safe to keep
building rather than on new modules: a database control suite that runs in CI,
eslint installed at last, and a pass over the interface — a grouped sidebar,
vertical tab rails on the two overloaded pages, and an empty state on every
screen that has one. No migration changed in that stretch.

Not started: AI recipe import, the wider reporting suite, and the native
shells (Capacitor/Tauri) in DOC1. Still not deployed anywhere, though the
configuration for it now exists.

## Done

### Costing
- [x] Cost engine on decimal.js — no float money anywhere. Gross qty from
      trim, line cost, waste and inflation buffers, tax, food cost %,
      contribution margin, recommended pricing. 26 unit tests, each encoding a
      bug that shipped or a figure from a real workbook.
- [x] Cascade: a price change re-costs every preparation and dish above it, in
      dependency order, safe against reference cycles. Uses the as-purchased
      price, because gross quantity already carries the trim — pairing both
      charged for waste twice and came out 25% high.
- [x] `recalculateAll` for whole-catalogue re-costing after a bulk import.
- [x] Per-entity waste, inflation and tax rather than global constants.
- [x] Reconciliation gate in CI against an independent golden master.

### Recipes and preparations
- [x] Full editors with live costing, ingredient autocomplete, nutrition and
      allergen panels.
- [x] **Method**: ordered preparation steps, prep and cook times, and internal
      notes that are excluded from printed sheets and exports.
- [x] **Status workflow** — SRS RCP-FUNC-006, RCP-BR-009/010. Draft -> Pending
      -> Actual with no shortcut; Actual requires a price, ingredients, a name
      and a method; only owners and admins may approve; every transition is
      written to an append-only audit table.
- [x] Guarded delete: refused while anything depends on it, with the blockers
      named and linked, and archiving offered instead. Archiving keeps every
      dish above it costing correctly.
- [x] Archived items hidden from lists by default, still findable by search,
      never offered in the ingredient picker (SRS AC5).

### Allergens
- [x] EU/UK 14 registry with codes, Lucide icons and alias mapping, per CPSM
      Appendix G. A code or icon never stands in for the written name.
- [x] Inheritance through the cascade, so an allergen reaches every dish built
      on the ingredient rather than only where someone saved a page.
- [x] Free-from claims derived from the registry, failing closed on anything
      unrecognised.
- [x] Menu-wide matrix with icons, printable and exportable, stating plainly
      that it is not a compliance record while unverified items remain.
- [x] Per-recipe attribution: which ingredient contributes which allergen, and
      through which preparation.
- [x] Verification workflow — inferred declarations are flagged with what to
      check, transitively, and cleared by a human.

### Output
- [x] Recipe sheets and preparation sheets to DOC4 §11.3 — single column, no
      chrome, in-house components asterisked and linked.
- [x] Collections: named packs that print as one document with a contents page.
- [x] Export as self-contained HTML files in a folder, including the
      preparations the dishes reference. ZIP writer written rather than
      depended on, validated with a real extractor.
- [x] CSV export of costings, products, suppliers and the allergen matrix,
      honouring on-screen filters.

### Data in
- [x] Supplier price-list import with a mandatory preview: unknown names,
      ambiguous names, unreadable figures and negative prices are reported, not
      skipped.
- [x] Recipe import from a sheet, resolving references and refusing to invent
      products.
- [x] Workbook-to-CSV converter, so a spreadsheet and a hand-written sheet are
      the same import.

### Data quality
- [x] Duplicate ingredient detection, graded by whether price, supplier and
      unit agree, with a transactional merge that repoints every line first.
- [x] Duplicate supplier detection and consolidation.
- [x] Nutrition distinguishes "no calories" from "nobody entered any", and
      labels partial coverage a minimum rather than a total.

### Inventory (SRS 4.10)
- [x] Stock held as an append-only ledger of movements, not a mutable number,
      so "why is this four kilos short" stays answerable a week later. The
      `authenticated` role has INSERT and SELECT on it and nothing else.
- [x] Par levels and reorder points per ingredient, editable on the product
      page. No par means "not stock-tracked" rather than "out of stock" —
      most of a 1.100-line catalogue is bought to order.
- [x] Stock list graded out / reorder / low / in stock, sorted by what needs
      attention, with the shortfall to par as a suggested order quantity.
      Untracked ingredients are hidden until searched for.
- [x] Receive stock and record waste against a reason, capturing the price at
      the time — so last month's waste stays valued at last month's price.
- [x] Count sheet with variance (INV-FUNC-002): expected quantities are hidden
      during entry, lines that agree are dropped from the review, and applying
      a count writes the correction it implies rather than overwriting history.
- [x] Movement history with who recorded what, and when.
- [x] Verified in the browser end to end against the local database: a receipt
      moved Shallot 3 -> 15 KG and re-graded it, a count of 9 against books of
      11 wrote a -2 COUNT movement and persisted across a reload.

Not built, and deliberately: multiple storage locations and transfers
(INV-FUNC-006), barcode scanning, photo documentation of waste, scheduled
count reminders, purchase-order integration, and theoretical-vs-actual usage
(INV-FUNC-005) — that last one needs production records the app does not yet
capture.

### Menu engineering (SRS 4.8)
- [x] Sales mix imported from a POS item-sales export. Verified against a real
      April export from another venue: 721 rows, 10 dishes matched, zero rows
      misread.
- [x] Finds the item table among the dozen summary tables a POS report stacks
      above it. Several of those also carry a "Name" column beside a "Count"
      column, so the header is chosen by how specific its quantity column is
      rather than by being first — taking the first read a table of cheque
      counts as a sales mix.
- [x] Stops at the blank row that ends the table, so the payment breakdown
      below it does not bury the skipped-rows list.
- [x] Category rows are filtered by not being the name of anything the kitchen
      cooks. These reports are hierarchical — a category row carries the total
      of the dishes beneath it — and importing one would count those sales
      twice. Every unmatched row is listed, biggest first, which is the only
      check that a real dish was not missed.
- [x] Refuses ambiguous names, duplicate rows, negative and unreadable
      quantities rather than guessing.
- [x] Classification crosses popularity against contribution in money, not
      food cost percentage: a dish at 36% food cost on a high price can
      contribute more per plate than one at 24% on a low price, and it is the
      money that pays the rent.
- [x] Popularity uses the Kasavana & Smith 70% rule rather than a plain
      average, which would put half of any menu below the line by construction.
- [x] Each quadrant states what to do about it.

- [x] An import is saved as a named period with dates, not held in the tab.
      A menu decision gets argued about, so everyone has to be able to open
      the same numbers. Periods can be switched between and removed.
- [x] Sample sales for three months, because the venue is not trading yet and
      the analysis cannot be seen working without units sold. Every period
      carries a SAMPLE flag and the page states in as many words that the
      figures are invented — so the day a real export arrives nobody has to
      wonder which months were real. Re-runnable from
      `supabase/seed_sample_sales.sql`, which leaves real imports alone.

Not built: the rest of Phase 6 — menus with sections, menu-level costing, and
menu allergen and nutrition summaries.

### Production planning (SRS 4.11)
- [x] Prep list from expected covers (PRO-FUNC-001 AC1, AC3): dishes explode
      through every level of preparation into what must be made, ordered so
      that anything a later preparation is built on comes first.
- [x] Whole-batch scaling. A preparation yielding 1 kg cannot be made 0,9
      times, so the sheet shows what is needed, how many batches, and what
      that actually makes — and the pull list covers the batches, not the
      exact need, which is what stops a prep cook running out mid-service.
- [x] Pull list with current stock subtracted (AC4), sorted so what is missing
      sits above what is merely needed, priced at current cost.
- [x] Refuses to add quantities in different units for the same ingredient,
      and reports it. Adding grams to kilograms would understate an order by a
      factor of a thousand and nobody would notice until delivery.
- [x] Missing ingredients, missing preparations, a preparation with no batch
      yield, and preparations used inside themselves are all reported rather
      than silently dropped.
- [x] Covers persist across a reload, and the sheets print apart — the prep
      cook and whoever opens the store are different people.
- [x] Verified in the browser against the local database: 10 covers of Beef
      burger and 10 of Squid & Guanciale produced 21 pull lines, of which
      Guanciale alone showed no shortfall because 22,5 kg was on the shelf.

Not built: production scheduling with dates, cooks and equipment conflicts
(PRO-FUNC-002), and kitchen display integration (PRO-FUNC-003) — both are
"Could Have" in the SRS and need a calendar and realtime infrastructure that
would dwarf the module. Theoretical-vs-actual usage (INV-FUNC-005) still
needs completion logging, which is PRO-FUNC-002 AC6.

### Jurisdiction and tax
- [x] Compliance profile per organisation: country, food-information regime,
      currency, standard and reduced VAT, and service charge — configurable
      rather than compiled in, so a second venue in another member state does
      not need a code change.
- [x] Set to EU food law (Regulation 1169/2011) at the EU standard VAT rate of
      21%.
- [x] Tax and service charge separated. The old 21% was documented as "11%
      Indonesian PPN + 10% service charge": identical arithmetic, different
      legal meaning. A service charge is the venue's revenue and is itself
      taxable; VAT is collected for the state. Folding them together works
      until somebody files a return or reclaims input tax.
- [x] Allergens already conform — the registry is EU FIC 1169/2011 Annex II.

Open, and needing a decision rather than a default: the reduced VAT rate is
deliberately null. Most EU member states put restaurant food on a reduced rate
and alcohol on the standard rate, so 21% is right for a drinks list and too
high for a food menu. Which reduced rate applies depends on the member state,
and guessing it would overstate tax on every food line.

### Purchasing (requisitions, approvals, orders)
- [x] Requisitions with cost centre, needed-by date, justification and lines,
      numbered per year from the highest existing reference rather than a
      count, so deleting one never causes a number to be reused.
- [x] Segregation of duties enforced by the database. An approval by the
      person who raised the document is refused by trigger, matched on both
      user id and email so a document raised before somebody had an account is
      still caught. Verified in SQL, not through a disabled button.
- [x] Approval authority by amount, held as policy data finance can change
      without a deployment. Seeded at: anyone with write access below 5
      million, ADMIN at or above it, OWNER at or above 25 million. Also
      enforced by trigger.
- [x] The screen states the rule before the button is pressed — who has to
      approve this amount, and whether you are disqualified for having raised
      it. A system that only reports refusals afterwards teaches people it is
      arbitrary.
- [x] Approvals are an append-only ledger capturing actor, role and the amount
      the decision was made against, so a later edit cannot re-describe what
      was approved. No update or delete grant.
- [x] Approved requisitions split into one purchase order per supplier, since
      an order is a contract with one company. Lines with no supplier are held
      back and named rather than guessed at.
- [x] Order totals, VAT and line totals maintained by trigger.

Receiving, invoices, three-way matching, budgets and committed spend were
written after this section and are recorded further down. What is still not
built: sending an order to a supplier — marking one "ordered" transmits
nothing to anybody.

### Traceability and food safety (EU)
- [x] Suppliers as records rather than a name typed on each product: legal
      name, VAT number, establishment approval number for products of animal
      origin under Regulation 853/2004, contact, terms and lead time. The 81
      free-text names became 74 suppliers — six spellings were one company
      typed twice, and 177 products were consolidated onto the largest.
- [x] Stock lots: lot code as printed, supplier, delivery reference, received
      date, expiry, and temperature on arrival as cold-chain evidence under
      Regulation 852/2004. Created as part of receiving, so the record exists
      because the delivery was booked in rather than as a separate chore.
- [x] Use-by and best-before are never conflated. Past a use-by date food is
      deemed unsafe under Article 14 and the system refuses it; past a
      best-before it says the food is still legal to use. A date with no kind
      stated is reported as unjudgeable rather than guessed — guessing one way
      throws away good food, the other way serves unsafe food.
      *This line was ticked from 0020 and was not true until 0061.* 0020
      refused a lot by its **status** — blocked, recalled, withdrawn — and said
      nothing about dates. The front end's own refusal was the whole control,
      which is one import route or one script away from no control at all, and
      the traceability screen told the reader "the database refuses to let it
      be used at all". Found by recording a batch in the browser and then
      asking what the database would actually accept. Nine checks in
      `10_use_by.sql` now hold it, including that writing the stock off as
      waste stays possible — a rule that refuses the write-off leaves a venue
      holding stock it cannot record getting rid of.
- [x] One step back (Article 18): supplier, lot, delivery note, date and
      arrival temperature for any lot, with anything missing named as missing
      rather than left blank. A gap in a traceability record is the finding.
- [x] Blocking, recall and withdrawal (Article 19) enforced by the database.
      A lot that is not OK cannot be consumed or transferred by any client —
      verified by SQL, not by a disabled button. Waste and returns stay
      allowed, because getting recalled stock off the shelf is the point.
- [x] Supplier certificates with expiry, surfaced 30 days ahead. An expired
      HACCP certificate is the same shape of problem as an expired ingredient.

Not built: one step forward beyond the kitchen — which service or batch a lot
was consumed by — needs production records the app does not yet capture.
Recall notification to the competent authority is stated on screen as the
operator's job, not automated.

### Platform
- [x] Supabase with multi-tenancy and RLS; anon revoked, cross-tenant reads and
      writes verified blocked.
- [x] TRUNCATE, TRIGGER and REFERENCES revoked from `anon` and `authenticated`
      on every table. TRUNCATE is not subject to row-level security, so the
      inherited platform grant would have let any signed-in user empty every
      tenant's data regardless of the policies.
- [x] Atomic cascade RPC — the fan-out commits or does not.
- [x] Optimistic concurrency on recipes, preparations and products.
- [x] Recipe status history shown in the editor.
- [x] Nutrition can arrive by import — optional columns on the product import,
      merged rather than replacing, so a file carrying only kcal does not blank
      macros entered by hand.
- [x] CI: three jobs, green. It failed on all seven of its first runs while
      reporting nothing, because it died at pnpm setup before a test ran. The
      static job runs typecheck, the unit tests, lint and the production
      build; the browser job runs the database controls against a schema
      rebuilt from empty before it starts a browser at all, because that step
      needs nothing but the schema and is the cheapest way to find a missing
      trigger.
- [x] WCAG 2.2 AA: axe, keyboard and screen-reader suites in both themes — 35
      tests on the desktop project. Defects found and fixed include unlabelled
      selects, a scroll region no keyboard could reach, tokens tuned against one
      background only, and a vertical tablist whose arrow keys moved along the
      wrong axis. That last one axe passed clean both before and after: a
      scanner cannot press a key.
- [x] Dark mode that survives a reload.
- [x] Catalogue re-reads when the tab regains focus, so a colleague's price
      change does not stay invisible until someone reloads.
- [x] Route-level code splitting and vendor chunks — app chunk 39 kB gzipped,
      down from 298 kB.
- [x] Command-K searching the whole catalogue, not four page links.
- [x] Dashboard as the food cost summary: blended cost weighted by money,
      dishes off target with suggested prices, and food cost by menu section.

## A red CI run that was not a regression

Two of three browser-job runs went red, including one whose only change was
a markdown file. The failing step was `supabase/setup-cli@v1`, not a test:
`version: latest` resolves the newest release on every run, and that network
lookup can simply fail. Pinned to 2.109.1. Worth remembering that a job dying
before any test executes looks identical to a test regression.

## Access control: the sixteen tables the grid never covered

- [x] **Audited every table with no section guard**, against a probe user with
      the CHEF role and every section explicitly NONE, reading each row back
      afterwards rather than trusting that the write had raised no error.
      Sixteen were writable. Four, by outcome:
      `job_roles.required_certifications` emptied — the array the rota and
      work-order assignment both read before letting anybody near a shift;
      `quiz_questions.correct_index` changed by the candidate;
      `board_posts.status` set to PUBLISHED, which 0053 had claimed no client
      path could do; and `leave_types.annual_entitlement_days` set to 99 on
      every type.
- [x] **Thirteen configuration tables now carry the guard**, under the section
      that owns them — including `department_approvers` under Parameters,
      because who may approve spend is a finance setting rather than an HR one.
- [x] **`parameter_changes` loses its UPDATE grant.** It records the value
      before and after every change to a protected number, and a record the
      same person can rewrite afterwards is not a record.
- [x] **Three self-service tables get an owner rule instead of a guard**,
      because a blanket guard would break the staff portal for the people it
      exists for: a sick note belongs to the person whose leave it is, and only
      the person a document was sent to may acknowledge it — acknowledgement
      is evidence they were told, not a box a colleague may tick.
- [x] Messaging gained the section it never had.
- [x] Re-proved after the fix, and self-service re-proved still working.

## Documents

- [x] `PLATFORM.md` — what the application has become: eight shared facts, a
      tree of units, capabilities rather than venue types, and a role as a
      capability at a scope. Replaces an earlier version that sorted customers
      into venue profiles, which was a tiering model wearing an analysis
      costume.
- [x] `UI_REVIEW.md` — a third-party interface review, assessed rather than
      transcribed. Noted, not scheduled.
- [x] Route slugs were rendering as page titles — "human-resources",
      "housekeeping". Five routes had no label and fell through to the raw
      path segment.

## Maintenance (EMS)

Assets, planned maintenance, work orders and meters. Roughly two thirds of it
is composition: a work order is the requisition machinery with a different
noun, and a maintenance plan is the HACCP control sheet with a different noun.

- [x] **One location tree for the whole venue**, not one per module, so
      "everything that ever happened in Villa 3" is one question. Guarded
      against cycles by walking up the tree rather than comparing to the
      parent — the cheap check catches A→A and the expensive failure is
      A→B→A, which hangs every recursive query instead of erroring.
- [x] **Asset register** with location, supplier, commissioning date,
      warranty, criticality and the certifications a job on it needs — the
      same vocabulary as job roles, deliberately, because a second one would
      mean a technician certified in one place and not the other.
- [x] **Work orders numbered in the existing per-unit daily sequence**
      (`WO-KIT-260919-001`), allocated by the database. Their own document
      type rather than the purchasing chain's shared stem: a work order is not
      a later name for a requisition.
- [x] **Assignment is refused, not warned about**, when the technician is on
      approved leave, no longer employed, or has no current certificate for
      the trade — checked against the day the work is *due*, not today, so a
      job next month cannot go to a ticket that expires next week. Proved in
      SQL: `Made Teknisi is not certified for this work on 22 Sep: ELECTRICAL`.
- [x] **The person who did the work cannot sign it off**, on the caller's JWT
      rather than on a field the client sends. A completion must also say what
      was done — forty rows saying "done" cannot explain why the same pump has
      failed four times.
- [x] **A plan advances on sign-off, never on completion.** Advancing on
      completion would let one technician clear a year of statutory
      inspections by marking them done.
- [x] **Meters with an append-only reading ledger.** Consumption is computed
      by trigger, so two clients cannot disagree about an interval. A
      cumulative meter reading lower than the last is refused unless the reset
      is declared and explained, and consumption across a reset is left null
      rather than guessed — a silent drop is how a month of utility cost goes
      missing.
- [x] **Parts are requisitioned through the existing chain**, linked back to
      the job. A stores process only engineering can see is how a venue stops
      knowing what it owns.
- [x] Views for what management reads: `maintenance_due`, `asset_health`
      (faults, downtime and parts spend against purchase cost) and
      `maintenance_manning` (open jobs and assigned minutes against who is
      actually rostered).
- [x] Repair-or-replace as a number rather than a feeling: repair spend as a
      share of purchase cost, with a critical asset watched sooner. An asset
      with no purchase cost is graded **unknown**, never healthy — grading it
      green would hide exactly the equipment most likely to be old.

Not built, and deliberately: photographs, QR scanning and the mobile shell.
All three need Supabase Storage and the Capacitor wrapper, which is
infrastructure rather than a column.

## Housekeeping

The room board, sheets, inspections and lost property.

- [x] **Room types carry two standards**, departure and stayover, because they
      are different jobs and costing them the same makes every sheet wrong in
      whichever direction the day leans.
- [x] **Sheets are balanced on minutes, never on room count.** Six villas and
      six standards are the same number and twice the work. Longest room first
      onto whoever has the most capacity left, deterministic on ties, because
      a proposal that shuffles between runs is one nobody accepts.
- [x] **Work cannot be assigned past somebody's rostered minutes**, refused by
      trigger rather than flagged. A sheet nobody can finish is the reason
      rooms get signed clean without being cleaned. Proved:
      `Nyoman Kamar is rostered 420 minutes on 19 Sep and this sheet would
      need 460`.
- [x] **An attendant cannot inspect a room they cleaned**, on the JWT, matched
      on both employee id and work email so somebody with no login is still
      caught. A failed inspection must say what is wrong.
- [x] **A room cannot be released as clean while an open emergency or high
      priority job stands against it.** The cross-check a standalone
      housekeeping product structurally cannot make — engineering has the job
      open, housekeeping has finished the room, and the front desk sells it.
      Only high and emergency block; a rule that blocked on a chipped
      skirting board would be switched off within a week.
- [x] **Occupancy is recorded, not known**, and the page says so. There is no
      PMS behind it, so the board shows how old each figure is and leads with
      how many are unconfirmed.
- [x] Clean is not sellable. Only inspected is — clean is the attendant's own
      opinion of their own work.
- [x] **Lost property held ninety days**, with a reference. Disposing early is
      possible and has to be written down; a return must name who it went to.
- [x] Amenities and linen are ordinary stock in the same ledger as the
      kitchen, so reordering goes through Purchasing like any other buy.
- [x] Append-only ledgers for room state and inspections; no update or delete
      grant on either.

Not built: a PMS integration, which is what would make occupancy real, and
public-area scheduling beyond ad-hoc tasks.

### Three bugs the testing found
- [x] A test harness that reported four controls working **that had never
      run**. The fixture they needed had aborted on an existing control (a
      leave decision must name its decider), so the later `UPDATE`s matched
      zero rows — which raises nothing. Replaced with a harness that asserts
      rows changed, not merely that no error was raised.
- [x] The work-order ledger recorded a sign-off **under the name of the
      technician who had just been refused permission to sign it off**, because
      the actor fell back to `completed_by_email` whenever there was no
      session. The control worked and its own audit trail contradicted it —
      the 0054 shape again.
- [x] A `CASE` over bare enum literals is `text`, so the inspection trigger
      was accepted by the migration and failed the first time a supervisor
      passed a room. Caught by inspecting a room, not by reading the SQL.
- [x] One test passed for the wrong reason: "an attendant on leave cannot be
      given a room" was actually firing the *not rostered* rule. Reaching the
      leave branch at all needs the shift published first and the leave
      approved after, because the rota already refuses the other order.

## Done since `121153f`

Stages 0 and 0.5 of `PLAN.md`. Six working branches, all merged to `main`
through pull requests on 2026-09-20 and 2026-10-03. Nothing in this section
added a table or a migration: it is testing, tooling and the interface.

### The database control suite

- [x] **98 checks in `supabase/tests/`, run by `run.sh` against any connection
      string**, across five areas: the section grid, the maintenance rules, the
      housekeeping rules, purchasing's segregation of duties, and the rota.
      Verified here on a schema rebuilt from empty: 98 checks, all passing.
- [x] **Proved to go red.** Dropping the work-order assignment trigger turns
      four checks red — one of them caught by reading the row back rather than
      by the write being refused — and the runner exits 1. A suite that cannot
      fail is decoration.
- [x] **Runs in CI**, before the browser suites and before the app is built,
      because it needs nothing but the schema and is the cheapest way to learn
      that a trigger has gone missing. It landed one commit after the suite:
      the token in use had no `workflow` scope, and GitHub refuses a push that
      touches `.github/workflows`.
- [x] The harness records the three false-pass modes this repository has
      actually produced, in `_harness.sql` rather than only in a commit
      message, because the next person to add a test needs them before they
      write it: an `UPDATE` matching zero rows raises nothing, a trigger may
      silently correct what it did not refuse, and a fixture that fails takes
      every later assertion with it. Now also in `AGENTS.md`.
- [x] Three of the suite's own assertions were wrong before they were right,
      each in a way it is built to catch: one passed because a column did not
      exist, one because the table was empty, and one because the user under
      test had been seeded as an administrator.

Honestly partial: 98 checks cover five areas, not forty-odd triggers one by
one. Costing, allergens, traceability and the vendor portal have no file here
yet — their controls are still proved only by the one-time SQL recorded further
up this document.

### eslint, and what it found

- [x] **`pnpm lint` runs.** The script had been in `package.json` since the
      first week and eslint was never installed, so the command failed and
      reported nothing. Measured here: 0 errors, 129 warnings.
- [x] **One real defect, found by `react-hooks/purity`**: `Date.now()` inside a
      `useMemo` on the housekeeping board. The memo was keyed on the board, so
      the staleness figure never changed as time passed and the same data
      rendered differently depending on when the component happened to
      re-render. Now measured from the moment the data arrived, which is also
      the more honest reading.
- [x] **29 pieces of dead code removed**, mostly imports left by refactors. The
      script that did it was wrong twice — it ate a name and left the `type`
      keyword in front of it, and it removed one `byId` that was in use because
      an identical unused declaration sat further down the same file. Lint
      caught the first and `tsc` the second, within a minute, which is the
      argument for having them.
- [x] The rule set is deliberately narrow and the reasoning sits at each rule
      in `eslint.config.js`: no style rules, no formatter, `any` warned rather
      than errored at the database boundary, and two React Compiler rules off
      because they describe what a compiler this project does not use would
      prefer.

### The sidebar, the rails and the empty states

- [x] **The sidebar is six groups rather than twenty items in a flat list** —
      Today, Culinary, Supply, Operations, People, System. The list had come to
      be ordered by the date each section shipped, which is the one ordering no
      user has a reason to know. Measured here: 20 destinations in 6 groups.
      Deliberately not collapsible: a collapsed group hides where something is
      from the person who least knows where it is, and the whole list still
      fits on a laptop screen.
- [x] **People and Purchasing have vertical grouped tab rails.** Eleven tabs
      and eight tabs are both past what a tab row carries. Still one tablist
      each, so arrow keys walk every tab in order and the group headings are
      hidden from assistive technology — which is what makes it a layout change
      rather than a restructuring.
- [x] **The `Tabs` component was styling vertical and behaving horizontal.**
      `orientation` was destructured out of the wrapper's props and used only to
      set a data attribute, never forwarded to the Base UI primitive. So in a
      vertical tablist Arrow Down did nothing and Arrow Right moved between
      tabs, which is the opposite of what WAI-ARIA specifies. It had been there
      since the design system landed and had never mattered, because nothing
      was vertical until now.

      Worth stating plainly: **axe passed with zero violations both before and
      after the fix.** Automated scanning cannot press a key. The only thing
      that found this was driving the keyboard, which is why that suite exists
      separately and why it now has a case for exactly this.
- [x] **A shared `EmptyState` component, adopted across the whole
      application** — an icon, what is not here, why, and where such a thing
      exists the button that fills it. Measured here: 40 uses across 13 files,
      and no one-line empty states left. The copy was mostly already good; what
      the screens lacked was shape and a way to act.

      `action` is optional and most of them do not take one, because most of
      these screens fill as a consequence of work done elsewhere — orders
      arrive because somebody ordered, certificates expire because time passed.
      Inventing a button that leads nowhere useful is worse than admitting the
      screen is waiting on something.

      The sixteen "Loading…" lines are untouched: a loading state is not an
      empty state and should stay one line.
- [x] A local component in `menu-engineering.tsx` also called `EmptyState` was
      predicted to collide the moment that file was converted, and did, on the
      first attempt. Renamed `ImportGuidance`, which is what it actually is.
- [x] Two things found while looking: "1 room have no recent occupancy", which
      only reads wrong when exactly one room is stale and so had survived being
      looked at several times; and the lost property screen offering "Book an
      item in" twice once the empty state grew its own button.
- [x] The header carries today's date beside the breadcrumb, computed once per
      mount rather than during render, because the purity rule refuses
      `new Date()` in a render path and is right to.

Two things the interface review asked for that are deliberately absent, and are
gaps in `PLAN.md` rather than oversights: a **service period** in the top bar
can only be derived from the clock, and no venue has told this application when
its services run — printing "Dinner" at six because six is usually dinner is
the guess refused everywhere else in this codebase. And **covers** live in one
browser's local storage, put there by the production page; putting a personal
working figure in a shared header presents one person's number as something
everybody agreed.

### Deployment configuration

- [x] **`vercel.json` states the install command, the build command, the output
      directory, and the rewrite every single-page application needs** — without
      which everything that is not a built asset 404s on reload. Assets get a
      long cache header, since their names are content-hashed.
- [x] The cause of a Vercel project failing on every pull request for months
      was not a broken build: there was no configuration in the repository at
      all, so Vercel was guessing at a pnpm workspace whose application lives
      in `apps/web`, and guessing wrong. Nobody noticed because `main` had not
      moved since August and the red check only appeared on a pull request
      nobody was merging.
- [x] `DEPLOY.md` corrected: it claimed the migration chain rebuilds 36 tables
      and 126 policies. It is 98 and 373. It now also says to run the control
      suite against the hosted database once the migrations are applied — a
      migration that applies is not the same as a trigger that fires.

**Still not deployed.** Two things remain and neither is a repository setting:
the Vercel Root Directory has to be the repository root rather than `apps/web`,
or `vercel.json` is never read and the workspace cannot be installed, and the
two environment variables have to be set in the dashboard. Worth knowing before
that happens: **without those variables the build still succeeds.** The
application checks `isSupabaseConfigured` and falls back to its mock catalogue,
so the failure mode is a deployment that looks perfectly fine and shows
invented data.

## Done since `546abcd`

Nine commits on `chore/pr-workflow-and-docs`, since merged to `main`.

### One reference number per transaction
- [x] **References say what, where and when**: `REQ-KIT-260809-001` is
      document type, business unit from the cost centre, the date, and a
      sequence restarting daily. It replaces `REQ-2026-0001`, which told a
      buyer nothing without opening the document.
- [x] **Allocated by the database, not the browser.** The old scheme read
      every existing reference and added one to the highest, so two people
      raising a requisition in the same second both computed 001 and the
      second was refused by a unique index mid-order. `next_document_reference()`
      holds a row lock for the statement; twenty concurrent psql clients
      produced a clean 001 to 020 with nothing refused.
- [x] **One document, one number, for its whole life.** REQ becomes PR on
      approval, PO on ordering, and the goods receipt and supplier invoice
      take the same number: `REQ-KIT-260809-003` → `PR-` → `PO-` → `GRN-` →
      `INV-`. "We are being chased for INV-KIT-260809-003, what was that?" is
      answered by eye instead of by a three-table join. A `purchasing_chain`
      view returns the whole transaction in one row.
- [x] **One requisition per supplier**, enforced where the requisition is
      raised. Two earlier commits invented numbering schemes for the pieces of
      a split request; the answer was that there is nothing to split. A
      request goes to one supplier, so it becomes one order, one delivery and
      one invoice. Lines with no supplier yet are grouped into their own
      request rather than refused — that pile is real and needs a decision.
- [x] A requisition that still ends up with two orders (imported data, or a
      venue that pre-dates the rule) leaves the chain visibly broken rather
      than colliding. That mismatch is the signal somebody needs.
- [x] Legacy references are recognised, kept, and deliberately excluded from
      counting, so the first new reference of the day does not follow
      `REQ-2026-0847` as 848.

### The assistant
- [x] **An assistant on every page, on the user's own API key.** DOC5
      specified a provider abstraction in July; this is the first thing built
      against it. Three providers behind one interface: Gemini by default
      (its free tier reads photographs, which is the capability a kitchen
      needs), OpenAI-compatible for Groq, OpenRouter and — the real reason —
      a local Ollama or LM Studio for venues that will not send their recipe
      book anywhere, and Anthropic for venues already paying for it.
- [x] The key stays in the browser. A key column in the database would be
      readable by everyone with access to the row, land in every backup, and
      still have to reach the browser to be used, because there is no server
      to call from. The settings screen states the limit that remains — a
      script on the page can read local storage — rather than implying
      otherwise. It is somebody's own money.
- [x] **The model may add an allergen and may never remove one** (DOC5 §6.1).
      Enforced by shape rather than by prompt: `mergeAllergenProposal` is a
      union, always, and the module exports no function that can remove one.
      Free-from and "safe to serve" claims are stripped from any answer, with
      the substitution shown rather than made silently.
- [x] Three bugs the tests found before a user could: `looseNumber` turned "a
      pinch" into a confident `0`; the free-from replacement text matched its
      own filter, so running the guard twice deleted its own warning; and
      Gemini reports a safety refusal as a `finishReason` rather than an HTTP
      error, which read as the model having nothing to say.

### Human Resources self-service
- [x] **The data model**: public holidays, birthdays, requests that are not
      absences, a community board and a company profile. A loan is not
      measured in days and a shift swap needs two shifts, so `staff_requests`
      carries a kind and a payload rather than forcing three shapes into
      `leave_requests`.
- [x] **The board is moderated before it is visible.** A post starts PENDING
      whatever the client asks for, and no client path writes PUBLISHED — the
      board carries a colleague's phone number and a price, and whoever has to
      deal with it going wrong should read it first.
- [x] **A decision can no longer be filed under somebody else's name.** The
      guard compared the caller's JWT email against the employee but recorded
      `decided_by_email` from the row the client sent, so the record could say
      Budi approved Budi's loan. It grants nobody an approval they could not
      already make; what it corrupts is the audit trail of a
      segregation-of-duties control, which makes the control decoration. The
      field is no longer read where there is a session.
- [x] **The HR home screen**: whether you are clocked in first, because that
      is done in a hurry twice a day; then what needs doing; then what has
      been sent. Four buttons rather than a menu — a menu is a question about
      where something is. A manager gets the same screen with approvals added,
      because a head chef is a member of staff who also approves things and
      splitting that in two means checking two places.
- [x] **Leave balances are a tested engine, not a query.** Pending requests
      count against the balance, because showing somebody twenty days when
      they have asked for fifteen invites a holiday they cannot take. Rejected
      and cancelled days give nothing back. Leave with no entitlement reports
      days used and never a remainder — "sick days remaining" reads as an
      allowance. An overrun shows as -3 rather than clamping to zero, because
      hiding it is how it reaches payroll unnoticed.

### Rules and workflow
- [x] **AGENTS.md** now holds the rules that have actually governed this
      codebase, each one traced to the failure that caused it. Three documents
      were stale, and `.github/copilot-instructions.md` was the worst of them:
      it told agents the repository contained no source files, through
      forty-six migrations and a working application.
- [x] A PR template whose load-bearing section is "how it was proved" — which
      flow was driven, which SQL was run to try to break a rule, and what the
      database said.
- [x] A false pass worth remembering, caught here: an UPDATE refused by RLS
      matches zero rows and raises no exception, so a test asserting "no
      error" proves nothing. Re-run with `get diagnostics row_count`.
- [x] **A second false pass, and a fourth way to produce one: an assertion
      that reads more rows than it asserts about.** "The kitchen department
      and the kitchen cost centre are one row" joined `departments` to
      `cost_centres` on the code and filtered only the `departments` side to
      the Demo venue. There are always five organisations while the suite
      runs — `_fixtures.sql` makes four auth users, each sign-up gets its own
      organisation, and each of those is seeded a KITCHEN unit — so the join
      matched five rows, one true and four false, and `expect_value` does
      `execute … into`, which keeps the first and discards the rest. The
      answer therefore came from heap order: green while the Demo unit was
      the earliest KITCHEN row, `got 'false', expected 'true'` as soon as an
      update, a vacuum or a different plan moved it. Read as a flake for as
      long as it was noticed, but the schema was correct on every one of
      those runs and the check had never once proved what it claimed. Fixed
      by naming the organisation on both sides of the join, which the unique
      index on `(org_id, lower(code))` then holds to exactly one row. The
      shape to grep for is a join between two org-scoped tables on anything
      other than a primary key; every other one in the suite joins on `b.id`.

## In progress / next up

> **Realtime sync** and everything else still open now live in one place:
> "Known gaps", at the foot of this document. That section was reconciled
> against the tree on 2026-10-25; this one is kept for the items it already
> records as done.

- [x] **The Playwright session token is not in this history.** This item
      claimed one sat at `3bbcc97` and that clearing it needed a force-push
      nobody had authorised. `3bbcc97` is not a commit in this repository, and
      a scan of all 85 commits finds no `tests/.auth/` path in any tree and no
      token string in any blob. `.gitignore` has excluded `**/tests/.auth/`
      since the near-miss that prompted the rule. Nothing to rewrite — which
      matters, because the repository is public.

## Found by the stage 0.5 interface work

- [x] **`react-hooks/purity` does not catch what its config comment claims.**
      The rule was added on the strength of finding `Date.now()` inside a
      `useMemo`, and it fires inside hook callbacks only — plain render bodies
      and `.map` callbacks sail through. The one that mattered was
      `development-tabs.tsx:144`, a late / not-late training badge computed
      from "today" at render time, so a page left open across midnight showed
      yesterday's judgement until something unrelated re-rendered it.

      That one, `rota-tabs.tsx`, `menu-engineering.tsx` and `settings.tsx`
      were fixed earlier by `lib/today`. The three print pages were not:
      `collection-print-page.tsx` (two calls), `sub-recipe-print-page.tsx` and
      `recipe-print-page.tsx` — which was not on this list and had the same
      shape. All now read the date once through `useNow()`.

      Worth knowing: on the collection pack the two calls were on the same
      sheet, so a pack printed at midnight could carry one date on its
      contents page and a different one in its footer, and the footer date is
      what "costs as at" means.

      The three print pages also hardcoded `id-ID`, so they were the only
      screens that stayed Indonesian whatever language the app was set to.
      They use the reader's locale now.

      The lint rule still does not catch this shape. Nothing was added to make
      it — a rule that would flag every `new Date()` in a `useState`
      initialiser as well would be noise, and the sweep that found these is
      recorded here instead.

- [x] **The avatar is a colour per person.** The constraint in this item was
      right and its conclusion was wrong: the only families clearing 4,5:1
      against their own initials in both themes were the four status colours,
      and a danger-red disc beside somebody's name in a row that also carries
      a status chip reads as a statement about that person. The answer was not
      to give up on colour but to add six tokens that are not status colours.
      `--avatar-tint-1` to `-6`, hashed from the whole name so colliding
      initials differ, measured 10,1:1 to 12,2:1 in both themes.

- [x] **The table container was a vertical scroll container and nobody knew.**
      `overflow-x: auto` computes `overflow-y` to `auto`. That is why a naive
      sticky header did nothing, and why the keyboard tab-stop logic — which
      only measured the horizontal axis — would have left rows reachable by
      mouse and not by keyboard the moment a height was capped. It now measures
      both axes, and observes the table itself, because a capped container
      stops resizing and rows arriving from the database would never
      re-trigger the measurement.

- [x] **The visual baselines are green again.** They had been stale for eight
      weeks and fifteen of seventeen failed; CI excludes the suite, so nothing
      caught it. Regenerated once for the whole stage, and rebound from
      `seed_catalogue.sql` — which `DEPLOY.md` applies at deployment and
      `db reset` does not — to `seed.sql` alone, so a fresh clone can
      reproduce them. ~~The iPad baselines are still stale and need their
      own pass.~~ Done with the CI work above: two of the seventeen were
      failing, both `sub-recipes-list`, and the diff was a sidebar item added
      since the baseline was taken shifting four labels down a row.
      Regenerated, and the iPad project runs in CI as well — the container
      has WebKit, so there was no reason to leave half the suite unchecked.

## Backlog

> Every item that used to be listed here — the organisation switcher,
> notifications, field-level audit history, the US allergen profile, the
> `refPercent` decision, AI recipe import, the untested network calls and the
> HR-case participant path — was also listed under "Known gaps" at the foot of
> this document, in different words. Nine items, each written twice, and the
> two copies had begun to disagree about what was done.
>
> **"Known gaps" is the list.** It was reconciled against the schema, the test
> suite and the source on 2026-10-25, and it says which items are still true,
> which had quietly been finished, and which was never a gap at all.

## Done earlier, up to `546abcd`

- [x] **Training, competency, reviews and HR cases now have screens**, as
      four more tabs on People. Competency is shown as a matrix — people
      across, competencies down — because that is the shape the question
      "who can cover the grill on Friday" is actually asked in.
- [x] **Hygiene: the venue's own HACCP control sheets**, numbered as their
      paperwork numbers them so an inspector asking for 3.1 finds 3.1. Taken
      from the real workbooks: cleaning schedules, hand-washing logs, cook and
      reheat temperatures, cooling, defrosting, dry ager, sushi rice pH, CCP
      monitoring, non-conformity, allergen testing, chemical inventory.

      The page leads with what has not been done rather than with the forms,
      because a folder of neatly completed sheets with three missing days is
      exactly what an audit finds and nobody notices in advance. A breach
      cannot be recorded without a corrective action — a recorded breach with
      nothing done about it is evidence you knew.
- [x] **Written quiz answers.** The venue's real quizzes are written, not
      multiple choice — "Please write the correct answer", then "List 3 items
      in Sushi Boat". A machine cannot mark that, so a question is now either
      auto-marked or marked by a named person, and the marker cannot be the
      person who sat it. Observation checklists are recorded separately,
      because passing a paper about carrying three plates is not the same as
      carrying three plates.

- [x] **Email adapter**, same shape as the WhatsApp one and for the same
      reasons. Written against a provider's HTTP API rather than SMTP,
      because a provider returns a message id in one request and handles
      deliverability, which is most of the actual work. Verified in dry run
      against a real queued message.
- [x] **Training, quizzes, competency, performance and HR cases.**

      Completing a course issues the certificate it grants, which closes a
      real loop: Budi was refused a Chef de Partie shift for a lapsed
      allergen certificate, passed the allergen course, and became rosterable
      in the same test.

      Quizzes are marked server-side and the correct answers are not granted
      to `authenticated` at all — a quiz marked in the browser is a quiz
      anybody passes by reading the page.

      Performance reviews carry no numeric rating, on purpose. The brief
      prohibits opaque scoring, and a number invites ranking people against
      each other rather than against what the job asks.

      HR cases are restricted to named participants plus owners, which is
      narrower than anything else in the system. A grievance readable by
      whoever opens the staff list is how an HR system becomes the thing
      people are afraid of.

- [x] **Tax rates are editable.** Rows with a name, percentage and note, one
      marked default, and a menu category can point at one. Nothing assumes a
      country. Seeded at the EU standard with the reduced rate carrying a note
      to set it to your member state's.
- [x] **Sourcing and RFQ**, both sides. A buyer creates a request, sends it to
      several suppliers, compares quotes side by side and awards with a
      required rationale. A supplier quotes through the portal and never sees
      another's price — proved in SQL, and the view behind their screen does
      not select another supplier's quote at all, so there is nothing to leak.
- [x] **WhatsApp adapter.** Runs outside the database, because a trigger must
      never make a network call — a slow provider holds a transaction open and
      a failing one rolls back the delivery that caused it. Reads the access
      token from the environment, never the database. Verified in dry run
      against real queued messages: it resolved a supplier's own number for a
      supplier message and the channel default for a venue one.
- [x] **The Playwright token is gone from history.** Force-pushed after
      confirming the remote was untouched, then reflogs expired and the
      repository garbage collected. Zero commits contain it, locally or
      remotely.

- [x] **Account deletion.** The membership guard refused the cascade from
      `auth.users`, so no account could be removed without disabling a
      trigger — and a GDPR Article 17 request could not have been honoured.
      The guard now stands aside when there is no session, which is a
      cascade, a migration or an administrator rather than a person using the
      app. Self-demotion is still refused.
- [x] **Contracts**, with effective-dated agreed prices, and an invoice check
      against them. That check is separate from the check against the order
      and not a substitute: an order raised at the wrong price makes the
      invoice agree with the order while both are wrong, and only the
      contract catches it. Notice dates lead the attention list, because
      `notice_by` is not `ends_on` and missing it is how a contract renews
      itself.
- [x] **Onboarding and offboarding.** Templates instantiated per person and
      copied rather than referenced, so editing the template next year does
      not rewrite what somebody was actually asked to do. Offboarding tasks
      can block: a leaver cannot be archived while their access is still live
      or their keys are still out, refused by trigger.

- [x] **Vendor portal.** A supplier contact is deliberately not a member of
      the organisation, so `auth_org_ids()` returns nothing for them and every
      existing policy in the system already denies them by default. Their
      access comes only from four narrow views. That is the safe direction to
      fail in: adding a supplier to the organisation and then subtracting what
      they must not see would mean every future table silently grants them
      something.

      Proved in SQL rather than asserted. A supplier sees exactly their own
      orders, and reads zero rows from `purchase_orders`, `products` and
      `recipes` directly. Acknowledging another supplier's order is refused.

- [x] **Communication cycle.** Requisition submitted and decided, order sent
      and acknowledged, delivery booked in, goods rejected, invoice held and
      approved, leave requested and decided. Raised by trigger rather than by
      the pages, so an import or a future mobile client tells the same people
      — a notification that only fires when somebody used the right screen is
      not a cycle. Venue and supplier audiences are separate, and the wording
      differs because what may be said differs.

- [x] **Shift scheduling and attendance.** A week rota, clock in and out, and
      rostered-against-worked variance.

      Working-time rules are the EU Working Time Directive (2003/88/EC), not
      invented thresholds — 11 hours daily rest, a break past 6 hours, 24
      hours weekly rest, 48 hours average weekly. Each warning cites its
      article so a manager can look it up. They are warnings rather than
      refusals: a manager sometimes has to break a rota rule and record why,
      and a system that simply refused would be worked around with a paper
      rota, after which nothing is visible at all.

      Two things the database does refuse outright, because they are unlawful
      regardless of intent: rostering somebody whose required certification
      has lapsed or is missing (852/2004 Annex II Chapter XII), and rostering
      somebody on approved leave. A draft passes; publishing is the
      commitment, so that is where the checks bite.

      A punch, once closed, cannot be edited — time becomes pay, so a record
      that can be quietly changed is one nobody can rely on. Corrections are
      separate records and cannot be approved by the person who asked for
      them. Both the original and the effective figure stay visible.

- [x] Membership management: invite by email, set roles, remove people, with
      privilege escalation refused by trigger. Was the blocker that made every
      segregation-of-duties control unusable — they need a second person and
      there was no way to add one.
- [x] Products carry a `version` column and get lost-update protection, the
      same as recipes and preparations. An earlier note claiming otherwise was
      stale.
- [x] Supplier and procurement module: requisitions, approvals, orders,
      receiving, invoice matching, budgets, analytics.
- [x] Menu engineering with real sales-mix, imported from a POS export.
- [x] RBAC and user management, in Settings.

### Access control and administration
- [x] **Per-section access.** Twelve sections, each person set to no access,
      read only or full edit, enforced by a trigger on every table the section
      owns rather than by hiding menu items.

      Migration 0036 shipped this with an ownership check that named no
      organisation. Sign-up creates an organisation and makes the new user its
      owner, so every user passed it and a member granted READ could write.
      0037 scoped it. The same hole existed twice in the hiring guard, which
      made department routing advisory. Both proved by test before and after.

- [x] Protected parameters with bounds and a full change log — target food
      cost, waste allowances, tax, and the spend above which an order needs an
      administrator or an owner.
- [x] Hiring approved by the department that pays for the person, with a named
      deputy. Self-approval refused.
- [x] Accounts added by invitation only. Nobody, including an administrator,
      sets or reads somebody else's password — which is what makes an approval
      in this system attributable to a person.

### The staff portal
- [x] **Every member of staff has an account**, and it is deliberately *not* an
      organisation membership. A portal user is denied by every existing policy
      by default; access exists only where a migration opens a door keyed to
      their own employee record. Proved: a commis chef sees 0 products, 0
      suppliers, 0 orders, 0 HR cases and exactly one employee row — his own.
- [x] Clock in and out with an optional geofence. A punch from outside is
      refused by a trigger naming the distance; one with no location is
      accepted and flagged rather than silently trusted.
- [x] Inbox for newsletters, rota, training material and policies. Opening
      marks read; acknowledging is a separate press, because "I opened this"
      and "I have read and understood this" answer different questions.
- [x] Exams graded in the database. The questions come from a view that does
      not select the answers, and there is no policy on `quiz_questions` for a
      candidate at all — so a score cannot be computed anywhere the candidate
      can reach. Results go to HR and to the named line manager.
- [x] Leave applications with a sick-note photograph. Health data under GDPR
      Article 9, so it is readable by the person and by whoever administers
      People, and by nobody else. Proved: a colleague sees zero.

### Hygiene
- [x] **A venue can upload its own HACCP templates** as CSV, with a preview
      before anything saves and header synonyms so a kitchen's own wording
      imports.
- [x] A form carries its own fields and limits, so a chiller log that knows
      5 °C reports "read 9.2 °C, above its limit of 5 °C" without anybody
      ticking a box — and the trigger then refuses the record until somebody
      says what was done about it.

### Inventory
- [x] **Periodic count sheets** download as CSV and upload back filled in. The
      sheet deliberately carries no expected quantity: a person who can see
      "expected 4" writes 4, and a test asserts the rendered sheet contains no
      stock figure so the column cannot be added back by accident.
- [x] A blank on a returned sheet is skipped, not zeroed.

### Products and purchasing
- [x] **Nutrition and allergens looked up from a product's name.** It proposes,
      never asserts: allergens always arrive with the product marked unverified,
      and silence is never turned into a free-from claim.
- [x] **A product can be bought from more than one supplier**, with each
      vendor's code, pack size, price and lead time, ranked on cost per unit
      derived by the database. Preference and price are kept apart — the screen
      says when you are ordering from the dearer one and does not reorder.
- [x] Ordering narrowed by supplier or by product category, with one button to
      add everything at or below its reorder point.

### Known gaps
> **Reconciled against the tree on 2026-10-25.** Every item below was checked
> against the schema, the test suite and the source rather than re-read. Eight
> were stale — done, and never ticked — and two pairs were the same item
> written twice in different sections. The stale ones are kept, struck through
> with what actually shipped, because a list that silently loses an item
> teaches nobody why it was there.
>
> The pattern worth noticing: every stale item was closed by work that had its
> own commit and its own tests, and nothing came back here afterwards. This
> document is written as the work happens and is therefore accurate about the
> day it was written and nothing else. **If you are deciding what to do next,
> verify before you start** — that is what this pass cost, and it is cheaper
> than building something twice.

### Still true

- [x] **A venue puts its own mark on its documents** (0128). Every printed
      sheet said CulinaryCoreOS in the footer and nothing about the venue but
      its name in text — the wrong way round, since the costing is ours and
      the document is theirs, and it goes to an accountant or a landlord who
      has never heard of us.

      A private `branding` bucket, `organizations.logo_path` holding the path
      rather than a URL, and the venue's mark at the head of the recipe
      sheets, the collection pack and every report PDF. Not in the
      application's own chrome: a logo on a screen the venue's own staff are
      already signed into is decoration, and a logo on a document is the
      point.

      **No SVG.** An SVG is not a picture, it is a document — it can carry
      script and reference things off the page. It is inert inside an `<img>`,
      which is the only way this is ever rendered, but these end up in PDFs
      sent outside the venue, and "safe because of how we happen to render it
      today" is a thinner promise than "it is a raster image".

      Whoever may change the venue's parameters may change its logo — the
      rule `organizations_update` already applies, said again on the bucket,
      because a column somebody cannot write and a file they can is not a
      control. 13 checks in `67_a_venue_puts_its_own_name_on_it.sql`, and
      writing them found two false passes of my own making: a fixture that
      assumed the bucket was empty, and a delete assertion that was being
      refused by `storage.protect_delete()` — which refuses *everybody* —
      rather than by the policy. It would have stayed green with no delete
      policy at all.

- [x] **A visual baseline that had been stale for two weeks.**
      `recipe-editor-dark-desktop-darwin.png` was last taken on 2026-10-18;
      the Reports item joined the sidebar on 2026-10-25 and that commit
      regenerated most of the set but missed this one. Found while checking
      something unrelated.

      Worth noticing *why* it survived: CI checks the Linux baselines and a
      developer checks the macOS ones, so the two sets can disagree
      indefinitely and only one of them stops a merge. The Linux set was
      current the whole time. Regenerated, and the only difference is the nav
      item that was supposed to be there.

- [x] ~~**Realtime sync does not work.**~~ It does, and the app uses it.

      The note this replaces said the channel subscribed without error and
      delivered nothing, and gave up there. It delivers. Reproducing the old
      result found why it looked otherwise, and it is the first false pass in
      `_harness.sql`: **the UPDATE used to test it matched no rows.** An
      UPDATE that changes nothing writes nothing to the WAL, so a working
      channel and a broken one are indistinguishable. I walked into the same
      trap on the first attempt here — the product id I was updating no
      longer existed after the database was rebuilt — and only saw it by
      asking how many rows the update had touched.

      Done, in 0127: `products`, `recipes` and `sub_recipes` are in the
      `supabase_realtime` publication with `replica identity full`, installed
      by a re-runnable function because `alter publication ... add table`
      raises on a table already in it. Full replica identity so a DELETE can
      still be filtered by venue — without it Realtime has only the primary
      key of a row that has gone and drops the event for everybody — and the
      cost is that every UPDATE writes the whole previous row to the WAL,
      which is why the list is three tables and not thirty.

      **Tenancy over the websocket is proved, not assumed.** Realtime is the
      one path that does not go through PostgREST, so none of the 1.461
      database checks covers it: a policy that holds for a REST read and
      leaks over a socket would be green in all of them.
      `apps/web/scripts/realtime-probe.mjs` puts three subscribers on one
      table and changes one row — a member of the venue, a member of another
      venue, and a client that never signed in. The member is told and gets
      the new value; the other venue is told nothing at all; the signed-out
      client receives `{"new":{},"old":{},"errors":["Error 401:
      Unauthorized"]}` — the event's existence and its table, with no venue,
      no row and no values. That last one is the platform's behaviour and is
      written down rather than left to be rediscovered: an unauthenticated
      socket can tell that some venue edited some product at some moment, and
      nothing more.

      **The client half**, in `use-catalogue-live.ts`: one channel on those
      three tables, and an event is a *signal* rather than data. The obvious
      design is to put the row from the event into the store, and it is where
      this would go wrong — a product row from the WAL is the product, not the
      costed view the stores hold, and `recalculateAll` is the only
      implementation of the rules that derive the rest. So the socket says
      "something changed" and `refreshCatalogue()` still says what.

      Coalesced on a 1,5 second trailing edge. One save here is one
      transaction that rewrites a product and every recipe the cascade
      reaches, so it arrives as a burst; a leading edge would re-read the
      catalogue mid-transaction and then stay quiet for the rows that
      mattered. Nothing happens on a hidden tab — a background tab re-reading
      1.100 products every time anybody saves spends a venue's bandwidth on a
      screen nobody is looking at, and `useCatalogueRefresh` already catches
      up on focus.

      **An open editor is safe, and that was checked rather than assumed.**
      The detail pages seed their form with a lazy `useState` initialiser, so
      a refresh underneath swaps the store and leaves the form alone. What it
      does change is the version the store holds — and the form still carries
      the one it loaded at, so saving on top of a colleague's edit raises the
      conflict it should, which `persistence.ts` already turns into a "Save
      conflict" toast with a Reload action rather than a silent overwrite.

      Proved end to end by `live-catalogue.spec.ts`: a second signed-in
      session renames a product, and the name changes on a screen that is
      already open, in about two seconds, with no reload. Falsified by
      unmounting the hook, which turns it red. CI runs it, and runs
      `realtime-probe.mjs` beside it — which meant taking `realtime` out of
      the services `supabase start` skips.

      **Two false signals cost time here and are worth knowing.** The first
      is the one that sank the original attempt: an UPDATE that matches no
      rows writes nothing to the WAL, and a channel that correctly reports no
      change is indistinguishable from a broken one. The second was mine —
      the test renamed a product to `T-live …`, which re-sorted it out of an
      alphabetically ordered, paginated list and out of the DOM. The screen
      was right and the test was looking in the wrong place. Both are written
      into the test's header, because the next person will reach for exactly
      those two shapes.

- [x] **Organization switcher** (0118). `member_preferences.active_org_id`,
      read by `auth_default_org_id()` — which is the point. That function is
      what `set_org_id()` stamps new rows with, so a switcher built in the
      client would have filtered the screen and left every write landing in
      the venue the database picked. The test writes a row after switching
      and checks which venue it went to; without the database half, it lands
      in the wrong one.

      The preference is checked against membership every time it is read,
      not only when it is set. Somebody removed from a venue they had
      selected would otherwise keep writing into it, with no cleanup job and
      a window as long as the row lives. A preference naming a venue they
      have left falls back to the existing order rather than failing — being
      shown the venue you still work at beats an application that refuses to
      load.

      The picker appears only for somebody who belongs to more than one.
- [x] ~~**Field-level audit history.**~~ 0126, and the general answer rather
      than a seventh ledger: `field_changes`, written by one trigger driven by
      a registry of 71 fields across 11 tables.

      **What a person enters, not what the engine derives.** Saving a price
      rewrites six columns on `products` and five of them are the cascade's
      work. Auditing all of them turns one edit into six lines and buries the
      one that matters — so the registry names the entered fields, which are
      also the only ones not reproducible from something else.

      **Three things it refuses to do, each for a reason worth keeping.** It
      does not copy the values of a bank account or a national ID: that would
      be a second copy of the most sensitive column in the database, under a
      different read gate, which 0080's erasure would then have to find.
      `values_withheld` marks those rows so a null is never read as "it was
      empty". It does not write one line per column on an insert or a delete,
      which is the row's creation restated twelve times. And it does not
      snapshot a deleted row, for the first reason again.

      **The read gate is WRITE on the section, not READ** — and the section is
      taken from the table's own `_section_guard` rather than restated, with a
      check that the two have not drifted. A cook needs the current price; the
      trail of who typed it is a supervisory question.

      **Two exceptions had to be found rather than designed.** Append-only
      refused the venue's own cascade, which made the foreign key impossible
      to honour — `supabase db reset` stopped dead on `seed.sql`. And the
      audit row for each cascade-deleted product failed that same key against
      a venue that was already gone. Both are now identified by the parent's
      absence, which no ordinary delete can produce.

      Screens: a History tab on the product, and Administration → Changes for
      the venue. Both say what they do not cover, because a trail that looks
      complete and is not gets used to rule things out.
- [x] **US allergen profile** (0119). Profiles are data: a venue picks one,
      `allergen_substances` names what is in the food without a
      jurisdiction, and `allergen_declarations` says which substances each
      profile requires declared and in what words — "crustaceans" in the EU,
      "crustacean shellfish" in the United States.

      Checking the stored data first changed the design. Nothing held an
      `EU14_` id: the tables carried informal tokens — `dairy`, `gluten`,
      `shellfish` — which the client resolved through an alias table on the
      way to the screen. Five distinct values in the whole database, so this
      was a normalisation rather than a six-table rewrite, and a trigger now
      keeps it normalised: `db reset` runs the migrations and *then* loads
      the seeds, so a one-time pass ran against an empty catalogue.

      **A profile never hides a substance.** Celery, mustard, lupin,
      sulphites and molluscs are not regulated in the United States and a US
      venue still sees them — on the label as "also contains", not among the
      declarations. The test pairs every US assertion with one proving the
      substance is still there.

      **Gluten is the interesting case.** The EU declares cereals containing
      gluten; the US declares wheat. A record saying "a gluten cereal" cannot
      be narrowed — nobody wrote down which — and dropping it is worse than
      over-declaring it. It is declared as wheat with `over_inclusive` set,
      and the sticker says it is a precaution. Wheat that is really rye
      inconveniences somebody; omitted wheat harms them.

      Still to do: the allergen matrix and the badges read the substance
      names rather than the profile's wording. The label — the legally
      dangerous surface — is profile-aware.
- [x] **AI recipe import.** A bridge, not a second importer.
      `recipeParseRequest` and `parseRecipeResponse` already existed;
      `engine/ai/recipe-rows.ts` turns a `ParsedRecipe` into the rows
      `planRecipeImport` has read since the sheet importer was written, so
      the column matching, the cost arithmetic, the duplicate-dish detection
      and the refusal to invent a product are all shared rather than written
      twice.

      That matters most for the refusal. A model will happily name an
      ingredient a kitchen has never bought, and a silently created product
      arrives with no price, costs the dish nothing, and makes the dish look
      cheap rather than look wrong. Going through the same planner means the
      unresolved line is dropped and reported, exactly as a CSV's would be.

      A line with no quantity is kept and reported rather than dropped —
      "a splash of vinegar" becomes a problem on screen, which is how
      somebody learns to check the original — and a quantity with no unit is
      never given one, because guessing grams is wrong by a thousand when it
      is wrong.

      The model's own admissions are shown apart from the importer's
      problems. A problem is a fact about the catalogue; a note is the model
      saying what it could not read, and a screen that stacked them together
      would invite somebody to trust both equally.
- [ ] **The assistant, WhatsApp and email have never made a real network
      call.** The guardrails are tested and the outbox drains correctly in dry
      run; what is unproved is the call itself, which needs keys and a Meta
      Business account that do not exist. *(Was listed three times across two
      sections. One item now.)*
- [x] ~~**The participant-can-read path on an HR case is untested.**~~
      `64_a_participant_can_read_their_case.sql`, and writing it found a
      hole. Covering the direction nobody had meant exercising the branch
      that matches a participant on their address rather than their account —
      the path somebody takes when they are named on a case before they have
      logged in. It read
      `lower(p.email) = lower(coalesce(auth.jwt() ->> 'email', ''))`, so a
      token with no email claim became the empty string and matched any
      participant row whose email was also empty: two parties equal because
      neither was anybody. A phone sign-up has no email claim, and `not null`
      on the column stops null while saying nothing about `''`. Fixed in 0124
      on both sides — `nullif` in the function so a blank matches nothing,
      and a check constraint so the blank row cannot be written. Each layer
      falsified on its own: dropping the constraint turns one check red,
      reverting the function turns the other.
- [x] ~~**Written-answer marking has schema and no screen.**~~ Built in
      0125 and `written-answer-marking.tsx`. The missing piece was not the
      screen: a marker genuinely cannot read `quiz_questions`, because
      `authenticated` holds no SELECT on it and should not — that is where
      the model answers live. So there was no way to hand a marker the
      answers without handing them to everybody, and the RPC that awards the
      marks had nothing to drive it. `written_answers_to_mark` is the
      marker's counterpart to the `my_exam_questions` view candidates
      already use: definer-rights on purpose, gated on People *write*, and
      excluding the reader's own paper — otherwise a manager reads the model
      answers to an exam they are about to sit, and whoever marks it
      afterwards is going through the motions. The first draft gated on
      `auth_can_write(org_id)`, copied from the RPC, which is an
      organisation-level question: a chef with no People access read the
      model answers until `23_exposure.sql` caught it.
- [x] ~~**The visual suite still does not run in CI.**~~ It does, and the
      baselines are bound to a container rather than to an operating system.

      The obvious fix — generate Linux baselines, run the suite on the
      runner — would not have held. Two Ubuntu machines do not render text
      identically either: font packages, fontconfig defaults and the Chromium
      build all move the glyphs, and this suite is tuned to catch 0,2% of the
      pixels changing. A baseline taken on one and checked on another is a
      coin toss, and a coin-toss check is the permanently-red job the old
      exclusion was avoiding.

      So both ends are pinned to `mcr.microsoft.com/playwright:v1.62.0-noble`,
      and `apps/web/scripts/visual-linux.sh` is the single command CI and a
      laptop both run — if they disagree, the disagreement is in the code or
      the database and not in how the suite was invoked. The script refuses to
      run if the installed Playwright has moved away from the pinned version,
      which is the way this would otherwise rot silently.

      **CI now builds the demo venue rather than just resetting.** The
      baselines are screenshots of what `seed_local_demo.sh` builds — the real
      catalogue, costed — and `db reset` alone gives a venue with an empty
      one. The accessibility suites gain from it too: a contrast check on an
      empty table proves nothing.

      Falsified rather than assumed. Adding one sidebar item — the sparse
      change the threshold was tuned for — moves 9.186 pixels, a ratio of
      0,01 against a limit of 0,002, and turns 16 of the 33 red. Changing a
      single nav *label* does not, which is the honest limit of a pixel
      budget and is why the a11y and screen-reader suites assert on text.
      Green twice in a row on both platforms, so it is not a flaky check
      traded for a missed one.
- [ ] Cascade `refPercent` from product yield onto recipe lines. **A decision,
      not a gap**, and it has been sitting in a list of gaps. Ref % is
      editable per line in the ingredient grid, so cascading it would discard
      a chef's intentional trim override. `cascade.ts:161` says so in the
      code. It stays undone on purpose.

### Was listed as a gap, and is not one any more

- [x] ~~An employee with no HR access cannot request their own leave.~~
      `leave_requests` now carries `leave_requests_own` and
      `leave_requests_own_insert` alongside the section policies, which is the
      `leave_attachments` owner shape the item asked for. The portal's
      `requestLeave` goes through it.
- [x] ~~The visual regression baselines are eight weeks stale.~~ Regenerated,
      and rebound to a database `supabase/seed_local_demo.sh` can rebuild —
      they used to be screenshots of a state nobody could reproduce. 32
      baselines, all passing. The date in the page header is masked, because
      a baseline carrying today's date can only ever match on the day it was
      taken. **CI still does not run them**, which is the half that survives
      above.
- [x] ~~`repository.ts` is 4,627 lines, 9% of the front end in one file.~~
      It is 31 lines — a re-export barrel over 23 modules split by area.
- [x] ~~Two organisation trees.~~ Unified onto `business_units`.
      `departments` is a view over it that returns `id AS cost_centre_id`, so
      the two trees are one tree seen twice. "What did the bar spend on
      staff" is answerable: `unit_labour_against_revenue`, and
      `unit_profit_daily` beside it.
- [x] ~~No pay rate and no unit revenue anywhere in the schema.~~ `pay_rates`
      (0064), `daily_takings` (0065), `labour_cost_daily`, `unit_profit_daily`,
      and payroll runs that export to a file (0114), scoped by department
      (0116).
- [x] ~~Never deployed, and `DEPLOY.md` is untested.~~ Vercel builds and
      deploys every pull request; the deployment check is green on #15. The
      failure mode the item named — a build succeeding without environment
      variables and serving the mock catalogue as real data — is still worth
      watching for and nothing asserts against it.
- [x] ~~The control suite covers five areas, not every control.~~ 58 files,
      1,307 checks, run on a schema rebuilt from empty on every push.
      Costing, allergens, traceability and the portal all have files now.
- [x] ~~The avatar is one tint rather than a colour per person.~~ Six
      `--avatar-tint-*` tokens in `index.css`, hashed from the whole name so
      colliding initials differ, measured 10,1:1 to 12,2:1 against their own
      initials in both themes.

### Not a gap, a correction to this document

- The **notifications** item said "nothing is sent anywhere" and that every
  case "needs a channel decision before it can be built". The machinery was
  built: `message_channels`, `message_channel_secrets`, `message_deliveries`
  with retry and backoff, an origin allow-list, `drain_outbox()`,
  `notification_preferences` (0105) and a WhatsApp adapter. What is missing is
  narrower than the item claimed — a live channel and a real network call,
  which is the item above.

### Reporting

- [x] **A reports section** surfacing the figures that had nowhere to be read.
      This application had eighty-three views and almost no reporting
      screens: profit by unit, labour against revenue, what the venue owes
      and how late, the pour cost of every bottle, and which hygiene
      breaches told nobody were all computed, tested, and reachable only
      from a psql prompt. A scan for views with no consumer in `apps/web/src`
      found twenty-eight; six of them were reports rather than internal
      plumbing, and those six are the page.

      It adds no arithmetic. Every figure is a column of a view, and the
      caveat columns are shown beside the numbers rather than filtered out
      to tidy a table — `unattributed_goods_cost`, `movements_with_no_cost`,
      `stuck`, `breaches_nobody_was_told_about`. The three that mean a total
      is less certain than it looks are summarised above the tables before
      anybody reaches one.

      Each report exports to CSV with its caveat columns included: the
      spreadsheet is where these get argued about, and a caveat that does
      not survive the export was never really attached.

      Three of the six have no demo data — cost of goods needs stock
      movements carrying a business unit, payables need supplier invoices,
      pour cost needs a measure configured — so they show the empty state,
      which says it cannot tell "nothing recorded" from "no access".

- [x] ~~**Trends over time.**~~ Built in 0120. `profit_trend(from, to,
      grain, unit)` returns, per period, the figures *and* whether they can
      be trusted: `is_open`, `days_in_period` against `days_with_data`, and
      the previous period's figures so the comparison is made in the
      database rather than guessed in the browser. A period with no revenue
      has no margin rather than a margin of nought. Grain is whitelisted to
      day/week/month/quarter/year and each length mapped explicitly —
      `('1 ' || grain)::interval` is a syntax error for 'quarter', which
      test 61 caught. No charting dependency was added: `trend-chart.tsx`
      is hand-rolled SVG, hatching incomplete periods rather than drawing
      them paler, because a paler bar reads as a smaller value. Proved by
      13 checks in `supabase/tests/61_trends.sql`.

- [x] ~~**Export beyond CSV.**~~ PDF, through the browser's own print
      dialog — the path the labels and collection packs already use. Every
      report carries "Print or save as PDF" beside "Download CSV".

      No dependency and no server. A generated PDF would have meant a second
      renderer to keep in step with the screen, and the first thing to fall
      out of step would have been the caveats: the blurb above each table is
      where the report says what it excludes ("stock with no unit on it is
      excluded rather than spread"), and a PDF of the figures without it is a
      number with no provenance. Printing the page keeps them together by
      construction rather than by remembering.

      What the sheet gains over the screen, because a document leaves the
      room: the venue's name, the period and the date it was printed, all
      three in ISO form. The first version used `toLocaleDateString` for the
      printed date and produced "11/9/2026" beside a period written
      "2026-10-10 to 2026-11-09" — one sheet, two date formats, and the short
      one reads as 11 September to half the world.

      Excel beyond CSV still needs a dependency and is still not done.
      Scheduled delivery is still blocked on the notification channel.

- [x] **The trend chart drew black bars, and the hatching was invisible.**
      Found while checking what the printed report looked like, and it was
      never a print problem: `trend-chart.tsx` asked for `var(--primary)` and
      `var(--muted)`, and Tailwind 4 publishes the theme as `--color-primary`
      and `--color-muted`. An undefined custom property makes `fill` fall back
      to its initial value, which is black.

      So every bar was black — including the hatched one. The hatch pattern
      fills itself with `--muted` and strokes with `--muted-foreground`, both
      undefined, so the tile was solid black on a black bar. The period that
      has not finished was pixel-identical to the ones that had, on the chart
      whose header says that distinction is "the whole reason the component
      exists rather than a `<Bar>` from a library". 0120 shipped it that way
      and five weeks of looking at it did not catch it.

      `--secondary` and `--foreground` in the button's hover mix, `--popover`,
      `--popover-foreground` and `--border` in the toast, and two sidebar
      tokens in the rail's shadow were wrong the same way. The sidebar's own
      widths were not: a component may define a token inline and read it back,
      and that one does.

      Guarded by `src/lib/css-tokens.test.ts`, which collects what the
      stylesheet defines and what the components ask for and compares them.
      Nothing else can: the compiler cannot see inside a string, eslint has no
      opinion about CSS, and the visual baselines do not cover the reports
      page. Writing it found that vitest stubs CSS imports to an empty string
      by extension — `index.css?raw` came back empty and the first version of
      the check passed while comparing nothing against nothing.

- [x] **A report for a section that had no data at all** (0130). The second
      phase of the reports work, and the first of six sections where the
      report and the demo data had to be built together. `production_report`
      puts the prep sheet and the completion record side by side — they have
      both been stored since 0060 and nothing had ever compared them.

      One row per planned service rather than per batch, because that is the
      grain a kitchen works in and it fits across a table at a Monday
      meeting. Three concerns come out of it: a service planned and never
      cooked for, preparation made with no sheet behind it, and a batch
      corrected after the fact.

      Two things it deliberately does not do. It does not subtract
      preparations made from dishes planned — a plan line is a recipe and a
      number of covers, a completion record is a preparation and a number of
      batches, and the only thing joining them is the cook's own plan
      reference. And it does not drop production that answered to no plan,
      which would make the report agree with the plan by construction.

      Two defects were found in it before it was committed, both in the
      version written a fortnight earlier. It called `venue_date()`, a
      function that does not exist and never has — the comment beside it
      claimed it was "the same function the rota and the takings use", which
      was invention. And it summed corrected batches twice: 0060 keeps both
      the superseded record and the correction, by design, so a report that
      sums the table reads high and reads entirely plausible. Test 69 asserts
      the arithmetic in full (2 + 0.5, not 2 + 1 + 0.5) rather than comparing
      the figure to itself; removing the exclusion makes it fail at 3.5.

      A third was found in the *test*. The check that a batch worked the
      night before still answers its service passed against a deliberately
      broken function, because the window was wide enough to contain both
      days — `_harness.sql`'s first false-pass mode in a different coat. The
      check now opens the period on the service, with the batch outside it.

      Proved by 19 checks in `supabase/tests/69_*.sql`.

- [x] **The Production section had no demo data, so nobody had seen any of
      it work.** `seed_production.sql`: four weeks of services, 36 plans, 135
      plan lines and 133 completion records, every choice a modulus of the
      day index rather than `random()` — the visual baselines are screenshots
      of this database and a seed that built a different kitchen each run
      would turn them red for nothing.

      It seeds the exceptions on purpose: three services nobody cooked for,
      two sheets with no dishes on them, ten batches with no plan behind
      them, six corrections, and four plans prepped the night before. A demo
      where every line is a problem teaches the reader to ignore the column,
      so they are a minority of the rows.

      No stock movements. A completion record does not post consumption —
      0060 derives theoretical usage as a view — and inventing `USAGE` rows
      would make stock on hand disagree with the opening balances in a way no
      screen explains.

- [x] **The report returned every venue the reader belonged to.** Found by
      reading 0129 again rather than by a failing test, which is the
      uncomfortable part. Row-level security answers "may I see this", not
      "is this mine": somebody who belongs to two venues may read both, so
      without an explicit scope the report returned two Dinner rows on the
      same date, no column saying which kitchen, and totals that were the sum
      of two. Every one of those rows was permitted, so nothing in the suite
      objected.

      `traceability_report` had scoped to `auth_default_org_id()` since 0129
      and this did not. Now it does, and test 69 proves it with a second
      venue the reader also belongs to: four rows with the scope, five
      without. The paired assertion matters as much — the reader *can* read
      the other venue's plan directly, so the count is four because of the
      scope and not because the row was invisible.

- [x] **`seed_local_demo.sh` could not finish on a machine where the stack
      had moved.** It hard-coded the API port, so when something else held
      54321 and the CLI published the gateway on 54329, it rebuilt the entire
      database and failed on the last step with "fetch failed" — leaving 115
      recipes costing nothing, which reads as a data problem rather than a
      port.

      The obvious fix was wrong. Reading the URL from `supabase status`, the
      way the script already reads the anon key, returns **the configured
      port and not the published one**: the CLI reports 54321 from
      `config.toml` while Kong is on 54329, so the status is no more accurate
      than the constant it replaced. That was only found by running the
      rebuild again and watching it fail in the same place.

      So the URL is now tested rather than trusted — probed against
      `/auth/v1/health`, corrected from `docker port` when it does not
      answer, and refused outright with the reason if neither works.

- [x] **The maintenance record had never been read by anything** (0131).
      0055 built a small CMMS — assets, work orders, an event log and planned
      maintenance on an interval — and gave it two views, `maintenance_due`
      and `asset_health`. Neither is a period report and neither is reachable
      from a screen. `maintenance_report` is one row per asset with work or a
      problem, statutory breaches first.

      It mixes two kinds of number in one row on purpose. `raised` and
      `completed` are of the period; `still_open`, `overdue` and the plan
      columns are as of today. Picking one would have been wrong both ways: a
      period-only report closes the month with eleven overdue statutory
      checks invisible, and a state-only one cannot be compared to last
      month. The column names carry the distinction and the caveats say it
      again in words, on screen and in all four exported formats.

      A work order counts if it was **raised or finished** in the period. A
      job opened in March and closed in November is November's work, and a
      report that counted only what was raised would show a quiet month after
      every busy one. Downtime is summed on completion alone: an open job's
      downtime is still accruing and is not a figure yet.

      The due date is `last_completed_on + interval_days`, with "never done"
      meaning "due today" rather than overdue — 0055's own formula, repeated
      rather than improved. Two derivations of when a statutory check falls
      due is how a venue ends up with a screen and a report disagreeing about
      whether it is in breach.

      It scopes to `auth_default_org_id()`, the venue the reader has
      switched to, like 0129 and 0130. Without it a reader who belongs to two
      venues gets two plant registers merged into one agenda with their
      downtime added together — and every row would be permitted, so no
      access test would object.

      Proved by 23 checks in `supabase/tests/70_*.sql`, three of them
      verified by breaking the function first: filtering on `raised_at` alone
      drops the completed count from 3 to 2, summing downtime over open jobs
      takes 135 minutes to 1134, and dropping the venue scope puts another
      venue's plant on the agenda.

- [x] **A test that passed against a deliberately broken function, twice in
      one day.** Worth recording because the shape repeats. The production
      report's "a batch worked the night before still answers its service"
      check passed against a function that filtered by date, because the
      window contained both days. The maintenance report's "downtime is
      counted on completion" check passed against a function that counted
      every job, because the open job in the fixture had no downtime
      recorded.

      Neither was a bad assertion. Both were assertions whose fixture could
      not distinguish the two behaviours — `_harness.sql`'s first false-pass
      mode arriving through the data rather than through the SQL. The habit
      that caught both is cheap: break the function on purpose and watch the
      test go red before believing it.

- [x] **The Maintenance section had no demo data either.**
      `seed_maintenance.sql`: fourteen assets, ten planned-maintenance
      schedules and seventy-three work orders over ninety days, with the
      findings seeded on purpose — two statutory checks past their date, one
      planned check, an asset out of service and one degraded, work orders
      open past their due date, jobs completed and never verified,
      emergencies, a job open seventy-four days, and work raised against no
      asset at all.

      Nothing is assigned to anybody. 0055 refuses an assignment to someone
      whose certifications do not cover the asset, who is on leave, or who
      has left; a seed that tripped it would fail halfway and leave the
      database half-built. That rule belongs in the control suite, which has
      it.

      The first version used a stride of 7 against 14 assets, and `7i mod 14`
      takes only two values — so twelve of the fourteen never saw a job and
      the report showed a venue with two machines. A modulus is only a spread
      if it shares no factor with the range.

- [x] **Housekeeping had five views and no rooms** (0132). 0056 built the
      module in September with `housekeeping_board`, `housekeeping_workload`,
      `rooms_to_inspect`, `my_rooms` and `housekeeping_replenishment` over it.
      The venue had four room types and **zero rooms**, so not one of those
      five had ever rendered a row. `housekeeping_report` is one row per room
      worked, ordered by what failed inspection.

      Three things the first version of it got wrong, all found by looking at
      the output rather than by the function erroring.

      **A room out of service disappeared.** It has no tasks *because* it is
      out of service, so an inner join to the sheet dropped it — and dropped
      it silently, which is how a room stays off the market for five weeks
      with nobody raising it. The concern written for it was unreachable code.

      **Every room looked identical.** The seed's status modulus keyed off
      `length(room_number)`, which is 3 for all twenty-four of them, so each
      room took the same branch every day and the report showed two dozen
      identical lines. The same mistake as the maintenance stride from a
      different direction: a modulus only varies if the thing being divided
      does.

      **"Out of service 0 days."** `rooms.state_changed_at` is rewritten by
      trigger whenever an inspection lands, so ages set before the work was
      seeded were silently put back to today, and every "for n days" figure
      read nought. Both the seed and the test now write them last.

      And one the test found by disagreeing: minutes were summed over
      *finished* tasks, which dropped every **rejected** clean. A rejected
      clean did not finish, but somebody spent forty-five minutes on it and
      the room was cleaned twice — so excluding it flattered exactly the
      cases a supervisor is looking for. The filter is now `actual_minutes is
      not null`: did this task consume anybody's time. `finished` stays a
      count of DONE and INSPECTED, because a rejected clean is not finished
      work even though it was paid for.

      Proved by 21 checks in `supabase/tests/71_*.sql`, three verified by
      breaking the function first: an inner join loses the out-of-service
      room, filtering minutes on status takes 80 allowed and 100 taken down to
      50 and 55, and dropping the venue scope puts another venue's floors in
      the sheet.

- [x] **The housekeeping seed had to seed the rota, and that is the finding.**
      0056 refuses to assign housekeeping to anybody without a PUBLISHED
      shift that day, and `shifts` was empty too — so a seed that simply
      assigned work would have failed on its first row. `seed_housekeeping.sql`
      publishes the shifts the work actually needs: twenty-four rooms over
      three floors, fifty-six shifts, two hundred and fourteen tasks and a
      hundred and forty-five inspections, twenty-six of them failed.

      It is not a rota seed and does not pretend to be one. But it does mean
      `housekeeping_workload` and `my_rooms` have rows for the first time as
      well, which is three views brought to life rather than one.

      Also recorded here because it was not obvious: a guest room **is** a
      location in this schema — `rooms.location_id` is unique — so the seed
      creates one location per room. Maintenance and hygiene hang their own
      records off the same place, which is the reason for the rule: a work
      order raised "in 305" and a room called 305 have to be the same row or
      neither module can answer the other's question.

- [x] **A test that only passed because a section had no data.** Seeding
      housekeeping turned test 30 red: it counted every row in
      `rooms_to_inspect` and expected one, which held only while the demo
      database had no rooms in it. Giving the venue rooms — some of them
      legitimately awaiting inspection — made it two.

      Nothing was wrong behind it, but the assertion was wrong before the
      seed existed: a count of one would have been just as green if the
      task under test had vanished and somebody else's room had appeared.
      What the line means is that the room the attendant just finished is
      visible to a colleague, and it now says that instead.

      Worth watching for in the three sections still to be seeded. An
      absolute count over a shared view is a false pass waiting for data.

- [x] **HR cases: a report that has to say whose caseload it is** (0133).
      Fourth of the six, and the first with a different access shape.
      Production, Maintenance and Housekeeping are section-gated — hold the
      section, see everything in it. `hr_cases` is not in
      `section_read_rules` at all: its read rule is `can_see_case`, a
      participant by user id or by email, or the organisation's owner.

      So the report is **intrinsically partial**, and two readers holding
      identical sections correctly see different reports. A head of HR who is
      not a participant on a case cannot see it, and "3 open cases" shown to
      somebody who can see three of eleven would be read at a meeting as the
      venue's caseload, written into minutes, and acted on. Every row carries
      `reader_sees_all`, true only for an owner — the same shape as the
      traceability report's `reader_sees_movements`, for the same reason.

      **It deliberately carries no names, summaries, detail or outcome text.**
      Not because the reader may not see them — they may, or the case would
      not be in the result — but because this exports to CSV, Excel, Word and
      PDF, and those files leave the system. A list of disciplinary cases
      against named employees, mailed round a weekly management meeting, is a
      disclosure the database cannot take back. `has_outcome` says whether
      anything was written down, which is the finding; the words stay in the
      application. That is a judgement rather than a schema rule, so test 72
      pins it structurally: the day somebody adds `employee_name`, the suite
      goes red and they have to argue with the comment above it.

      Proved by 21 checks in `supabase/tests/72_*.sql`, two verified by
      breaking the function first: forcing `reader_sees_all` true makes a
      partial report claim to be whole, and dropping the venue scope puts
      another venue's caseload in the sheet — which, because the reader owns
      that other venue, would also have flipped `reader_sees_all` on.

- [x] **Two date bugs in the HR seed, both of which still looked like
      dates.** `seed_hr_cases.sql` set "when was this last touched" in a
      later UPDATE as `opened_on - current_date`, which is negative for a
      case opened in the past; Postgres keeps the sign through `%`, so
      subtracting it put `updated_at` three weeks into the **future** and the
      "nothing changed on it" concern could never fire on any row.

      Corrected, it then reported a case opened 34 days ago as "nothing
      changed for 37 days" — changed before it existed. The staleness now
      lives in the insert where it can be clamped to the case's own age.

      Recorded because neither looked wrong. A date in the future and a date
      before the record began both render as a date, and the only reason
      either was caught is that the concerns they drive were conspicuously
      absent from every row.

- [x] **`hr_cases` has no history at all.** Found while writing the report
      rather than looking for it. There is no case event table — `hr_cases`
      and `hr_case_participants` are the whole module — and `hr_cases` is not
      in `audited_tables` either, so the most sensitive records in the system
      are the only ones with no field-level history. "When was this last
      touched" can therefore only be answered by `updated_at`, which moves on
      any edit; the report's concern says "changed", not "worked on", because
      that is all it can honestly say. **Not closed here.**

- [x] **The front door, and how long it took anybody to answer it** (0134).
      Fifth of the six. 0066 gave the venue one front door and five request
      types have existed since it was created; not one request had ever been
      raised, so the Requests screen, the chaser in 0068 and this report were
      all looking at an empty table.

      **A row is a kind of request, not a department.** The department was the
      obvious choice and it is wrong: the promise lives on the *type*
      (`respond_within_hours`), so a department taking "Something is broken"
      within four hours and "We have run out" within twenty-four has no
      single figure for whether it answered in time. Aggregating would
      average two different promises into a number that means nothing. The
      receiving department rides along on the row instead.

      **Two kinds of lateness, kept apart.** `answered_late` is history — it
      was answered, after the promise had gone, and nobody can change that.
      `overdue_now` is a list of people still waiting, and the only figure on
      the page anybody can act on. Adding them produces something that is
      neither.

      **A type that promises nothing is not on time.** `respond_within_hours`
      is nullable, so `respond_by` can be null and `respond_by < now()` is
      false for it — correct arithmetic, wrong conclusion. Those are counted
      separately and the configuration gap is named.

      Unlike the four before it this report is the same for everybody:
      `requests_read` is `org_id in auth_org_ids()` with no section and no
      unit, which is what "one front door" means. Test 73 asserts that with a
      reader holding NONE on every section, so the day somebody adds a gate
      "for tidiness" the suite stops them.

      Proved by 18 checks in `supabase/tests/73_*.sql`.

- [x] **Average time to answer was measured from midnight.** The first
      version of 0134 averaged from `raised_on::timestamp` — the start of the
      day a request came in — rather than from `created_at`. Every afternoon
      request therefore carried eleven or twelve invented hours, and a
      two-hour promise showed a sixteen-hour average answer time while only
      two of thirteen were actually late.

      Caught because those two figures contradicted each other on the same
      row. Nothing else would have: sixteen hours is a plausible number and
      the column had no second opinion. The test now raises its fixtures at
      14:00 for the sole purpose of making the wrong answer (24.5) and the
      right one (10.5) impossible to confuse.

- [x] **A modulus correlated with the thing it was varying against, for the
      third time this session.** `seed_requests.sql` picked the kind of
      request with `1 + (i * 5) % 6` while the status cycled on `i % 12`.
      Twelve is a multiple of six, so the two were not independent and
      **every rejection in the whole seed** landed on one kind — seven of its
      thirteen requests rejected, and none anywhere else.

      After `length(room_number)` being 3 for every room and `7i mod 14`
      taking two values, the pattern is clear enough to write down: a modulus
      is only a spread if it shares no factor with its range *and* no factor
      with every other modulus derived from the same counter. All three now
      hash the index instead.

- [x] **The venue scope here is pinned only as a pair, which the test says.**
      0134 filters the venue twice — on `requests` in the CTE and on
      `request_types` in the final join — and either alone is sufficient,
      since a request can only point at a type in its own organisation.
      Removing one changes nothing and the check stays green; it goes red
      only when both are gone. Found by mutating them one at a time and
      watching nothing happen. Both are kept; the test records why a future
      reader deleting one as redundant will not be caught.

      Also noted, not changed: "Somewhere needs cleaning" routes to
      Administration rather than Housekeeping, and three of the five types
      route to Administration, which looks like a default rather than a
      decision.

- [x] **Seeding requests turned nine existing checks red, all correctly.**
      Three files: `15_requests.sql`, `16_escalation.sql`, `21_overview.sql`.
      Nothing was wrong behind any of them. Every one was an absolute count
      over a shared table or view that could only ever have been written
      while that table was empty.

      - *"five of them — the five shapes Part C named"* counted every request
        type in the venue. It forbade the venue ever configuring a sixth,
        which was never what the line meant. It now asserts the five named
        ones exist.
      - Two `request_load` counts expected one and nought and read 58 and 17.
        Neither number said anything about the two requests that test raises.
        They are now scoped to those requests, with a separate check that the
        load view is counting them — which is the part worth covering.
      - Four sweeps in `16_escalation.sql` counted everything
        `chase_unanswered_requests` touched, and two `told_email` reads came
        back null because somebody else's request sorted first. The sweep
        returns `request_id`, so they now say "it chased *this*".
      - Two overview tiles expected one and read 8 and 9. The claim there is
        that a three-day-old unanswered request is *still counted today* —
        a statement about a delta — so a baseline is taken first and the
        delta asserted.

      This is the second time a seed has done it: housekeeping did the same
      to `30_portal_frontline.sql`. The pattern is worth stating plainly. An
      absolute count over a shared table is a false pass waiting for data:
      it passes today because the table is empty, it would pass just as
      happily if the thing under test vanished and something else appeared,
      and it goes red the moment anybody adds realistic data. Three of the
      four kinds above could have been written correctly from the start at no
      extra cost.

- [x] **What the last shift left behind** (0135). The sixth and last. 0071
      built the shift handover and nothing had ever been in it, so the board
      had never shown a row and neither the writing nor the reading half had
      been looked at.

      One row per department, because the chain is per department: the
      Kitchen's Tuesday says nothing about whether the Bar wrote one. Three
      failures, deliberately counted apart because they are not
      interchangeable — **nothing written**, **written and never published**,
      and **published and never acknowledged**. Drafts come first: 0071 makes
      DRAFT mean nobody else can see it, so that department handed over
      nothing while believing it had.

      A fourth, counted separately again: a handover **published with no
      items and nothing in the summary**. It satisfies every check in the
      system and tells the next shift nothing, which is the shape every
      tick-box process eventually takes.

      Proved by 19 checks in `supabase/tests/74_*.sql`, four verified by
      breaking the function first: letting a draft count as covered, dropping
      the trailing edge from the gap calculation (8 days becomes 7), removing
      the section guard, and inner-joining to the handover table (the
      department that writes none disappears).

- [x] **The one report in the series that has to check access itself**, and
      the reason is the grain. Every other one lets row-level security
      decide: read the gated table as the caller and a reader without the
      section gets no rows because there are none to get.

      A row here is a *department*, and `business_units` is shared — "the
      venue's departments, named on every screen". So the row set survived
      RLS untouched and only the counts came from the gated tables. A reader
      with no Handover access was handed five departments with nought in
      every column: a report stating that **nobody in the venue had written a
      handover all month**, which is a different and much worse claim than
      "this is not yours to read".

      Found by the test asserting zero rows and getting four. 0135 now checks
      `can_read_section` explicitly, and both the function and the test say
      why it is an exception rather than a tidier way of doing the same
      thing.

      Worth generalising: a report whose grain comes from a shared table does
      not inherit the gate on its figures. Three of the six in this series
      take their grain from the gated table itself and are safe by
      construction; this one does not, and nothing but a test would have said
      so.

- [x] **The handover seed was not re-runnable, and only the second run said
      so.** It cleared `handover_items` before `handovers`. 0071 refuses to
      delete an item from a *published* handover — "the record is what
      somebody read" — so the first run worked against an empty table and
      every run after it failed.

      The guard allows the delete once the parent is gone, and `on delete
      cascade` removes the parent first, so deleting the handover takes its
      items with it. Reversed, and proved by running it twice and comparing
      the figures.

      Every seed in this series claims to be safe to run more than once. This
      is the first one where that claim was false, and it was false in a way
      no single run could reveal.

- [x] **The handover seed covered half the month the page opens on.** The
      Reports page defaults to last month; a twenty-eight-day seed ending
      today covers roughly half of it, so the Handover tab opened reporting
      twenty-six of thirty-one days missing for every department — an
      artefact of the seed's length, not of anything the demo venue did.
      Extended to sixty days, which covers any whole month the period picker
      offers. Housekeeping's deliberate quiet stretch was widened with it, or
      it would have shrunk to a rounding error in the longer window.

      Worth checking in the other five: production and housekeeping are
      twenty-eight days, maintenance ninety, HR cases a hundred and eighty,
      requests sixty. The short ones are fine because their reports are read
      for the current period rather than against a month boundary, but it is
      the kind of thing that looks like a product defect to anybody opening
      the page cold.

- [x] ~~**The dashboard counts a draft as a handover.**~~ **Fixed in #30**
      (`290d258`, "The dashboard counted an unpublished draft as a
      handover"): the Bar tile now reads "handover written, not published",
      and the dashboard baselines retaken in #34 show it. Found while checking
      what the handover seed would do to the overview tiles, and **not fixed
      here** because it is a dashboard change with its own blast radius.

      `unit_overview.last_handover_status` and `last_handover_on` (0074) take
      the most recent handover for a department with no filter on status, and
      `overview-tiles.tsx` uses the status only to choose between "no handover
      written" and "last handover ⟨date⟩" — it never shows that the status is
      DRAFT.

      So the demo venue's Bar, which writes one every third day and publishes
      none of them, appears on the dashboard as a department handing over
      normally. 0071 is explicit that a draft is visible only to its author,
      so that tile is telling the reader the opposite of what happened.

      It is the precise failure `handover_report` was built to surface, and
      the tile is actively hiding it. A fix is probably one line in the
      component — "last handover 17 Nov (draft)" — plus a baseline
      regeneration.

- [x] ~~**The visual suite's dashboard does not show what the dashboard shows,
      and I cannot say why.**~~ **No longer reproduces (2026-12-02).** The
      baselines retaken in #34 inside the pinned container show "45 unread
      handovers" and dated last handovers on every tile, exactly as the
      running app does. The cause was never isolated; the seed order and the
      #30 handover fix both changed in between, so if it returns, start there. Open question, recorded rather than guessed at.

      After `seed_handover.sql`, the running application's dashboard shows
      "45 unread handovers" in the alert line and "last handover 2026-11-17"
      on all five department tiles. The container that renders the baselines
      shows neither: "Unread handovers 0" and "no handover written" on every
      tile. It does so **reproducibly** — `visual-linux.sh --update` rewrote
      nothing, and a following check run passed 33 of 33 — so it is not a
      race.

      What rules out the obvious answers:

      - Same user. `auth.setup.ts` signs in as `demo@culinarycore.local`,
        which is the account the browser check used.
      - Same database. The script reads the published Kong port from
        `docker port` and passes it in; the container's requests figures are
        the seeded ones.
      - Same row of the same view. The Administration tile in the baseline
        shows "2 requests past the promise" **and** "no handover written".
        `unit_overview` produces both columns in one row, so a reader that
        can see `requests_overdue` there should see `last_handover_status`
        too.
      - The data is visible to that user: querying `unit_overview` as the
        demo user returns PUBLISHED for four departments and DRAFT for the
        Bar.

      What this does and does not mean. The baselines are self-consistent
      with the harness, and CI runs the same harness the same way, so CI will
      be green — the suite is not broken in the sense of failing. But if the
      container is screenshotting a dashboard that differs from the one users
      see, the suite is guarding something other than the product, and that
      is worth more than the hour I had for it here.

      Next step for whoever picks it up: have the container dump
      `unit_overview` as it sees it, rather than inferring from pixels.

- [ ] **Custom report builder** (DOC1 RPT-FUNC-005). **Recommended against,
      and recorded here so the decision is visible rather than forgotten.**
      This system's discipline is that a figure carries its caveats —
      `never_counted`, `thin_evidence`, `sales_partly_unmapped`,
      `over_inclusive`. A builder that lets somebody pick columns and group
      them strips exactly that, and produces a number with no provenance,
      which is the thing `METRICS.md` exists to prevent.

## The first hosted run (0122, 0123)

Staging exists: `culinarycoreos-staging`, `ap-southeast-1`, all migrations
applied. Pointing the control suite at it for the first time — the step
`DEPLOY.md` §1 has described since before there was a hosted project to run it
against — turned **19 checks red that had never been red in CI**.

- [x] **A grant without a revoke means nothing on a hosted project.** 87 of
      121 migrations end with `grant select on x to authenticated` and no
      `revoke` first, because locally a new table starts with no privileges.
      A hosted project's `alter default privileges` grants all on every new
      table to `anon` and `authenticated`, so those grants added nothing to
      what was already there. 148 of 163 tables differed from local; `anon`
      had gained SELECT on 145, `authenticated` DELETE on 51, UPDATE on 25,
      INSERT on 14. Nothing had been lost anywhere. Fixed in 0122.
- [x] **The same thing one layer up, on functions.** PostgreSQL grants
      EXECUTE to PUBLIC by default. `drain_outbox` and `attempt_delivery`
      were callable by any signed-in user — the scheduler's job, out of the
      scheduler's hands. 35 functions, fixed in 0123.
- [x] **No data was exposed, and that was tested rather than assumed.**
      Row-level security is on for every table an authenticated user can
      write to, with no exceptions, and it held in every probe: an owner
      rewriting their own AI allowance changed 0 rows, the parameter audit
      trail refused outright, and a signed-out visitor reading employees,
      takings, suppliers and organisations got 0 rows from each. Three
      policies in the schema are reachable by `anon`, all three the allergen
      registry, which is public reference data by design. The loss was depth:
      the model wants a privilege *and* a policy to agree, and only the
      policy was arguing.
- [x] **The suite could not run against a hosted project at all.** Its
      fixtures read `where name = 'Demo Kitchen'`, which only `seed.sql`
      creates, and `db push` applies migrations and no seeds — while
      `DEPLOY.md` is explicit that `seed.sql` must never be loaded on a hosted
      project, since it carries a demo owner whose password is in this public
      repository. The fixtures create the venue themselves now. Two allergen
      checks had the same shape: one failed on an empty `products` table while
      the one above it passed vacuously over the same empty table.
- [x] **`63_the_privilege_boundary.sql`**, so the next occurrence is caught
      rather than reasoned about. It sweeps every table in the schema rather
      than a list. The hosted defaults belong to `supabase_admin` and no
      migration running as the project role can remove them, so the guarantee
      is "not unnoticed", not "not again".

> **A green CI run says nothing about a hosted project.** Three drafts of 0122
> were wrong before one was right — a blanket revoke reached views and
> exposed the scheduler's job list; a list derived from `has_table_privilege`
> stripped the 24 column-level grants `employees` depends on, because a table
> privilege being absent is exactly what a column-granted table looks like.
> Each was caught by the suite, and none would have been caught by reading
> the diff.

## Open questions for the user

Three of these block work that is otherwise ready to start. They are
questions rather than recommendations because guessing produces something
that has to be unbuilt, and unbuilding an integration is more expensive than
waiting for an answer.

### Blocking

- **Notification channel.** The outbox, retry, backoff, origin allow-list and
  per-person preferences are all built and tested; the WhatsApp adapter
  drains its queue correctly in dry run. Nothing has ever been sent, because
  sending needs a decision and then credentials: WhatsApp Business via Meta
  (an approved template and a business account), email via a transactional
  provider, or both. **Which, and whose account?** Until that is answered an
  invitation is not emailed, an approval request does not reach the approver,
  and a purchase order marked "ordered" transmits nothing to the supplier.
- **Deployment target.** Vercel builds and deploys every pull request, so the
  front end has a home. What has never been decided is where the *database*
  lives in production — a hosted Supabase project, self-hosted Postgres, or
  the existing project promoted. The failure mode to watch for either way is
  a build that succeeds without environment variables and serves the mock
  catalogue as though it were real data. ~~Nothing asserts against that
  yet.~~ CI now does: a production build with the variables stripped must
  fail, and must fail on the guard in `vite.config.ts` rather than by
  accident. Outside that one path — `pnpm dev`, a preview deploy — a banner
  states it on every screen instead.
- **POS and accounting.** Named here rather than guessed at. Earlier passes
  of this document carried recommendations — QuickBooks and Xero at launch,
  Zoho Books secondary, integrate payments through a POS rather than
  building them — and those are reasonable opening positions, but none of
  them is a decision and none should be built against until one is. **Which
  POS first?** is the question that actually gates work, because the sales
  import already exists and has no counterpart to import from.

- **Where the selling entity is incorporated, and whether it will sell
  outside Indonesia.** This decides the payment provider and nothing else
  blocks the billing integration. Stripe does open Indonesian accounts —
  settling IDR by virtual-account transfer — but an Indonesia-based Stripe
  account **cannot take cross-border transactions at all**, so it works until
  the first non-Indonesian customer, who then has no way to pay. If the
  invoicing company is Indonesian and the product is meant to sell abroad,
  that is a corporate-structure decision before it is a technical one. The
  database half of billing is built and needs no answer to this (0121); the
  webhook and checkout cannot start without one. See
  `docs/programme/DEPLOYMENT_AND_BILLING.md`.

### Not blocking, but worth answering before the pricing is printed

- **Target launch markets**, which set the tax, currency and compliance
  defaults — VAT against Indonesian PPN, UAE WPS payroll rules against the
  Indonesian equivalents. The schema is market-neutral today and the
  regulations it encodes are EU; a venue outside the EU inherits rules that
  may not be theirs.
- **The name**, **the pricing model**, and **bring-your-own-key against the
  platform key** — all three have written recommendations in
  `docs/commercial/`. The AI key question is built both ways and needs no
  further decision to ship; the other two are yours.

### Simphony-grade dashboard (from the R&A research in docs/research/)

- [x] **The dashboard leads with the money, over a period you choose** (0136).
      The research into Oracle MICROS Simphony found its dashboard leads with
      a single tile — net sales *today vs same-day-last-week vs
      same-day-last-year, with variance* — and that CCOS computed every part
      of this and showed none of it. `financial_summary(from, to)` sums the
      venue P&L (`unit_profit_daily`) over one range; the dashboard asks three
      times, for the chosen period, the one before it and the same period a
      year ago, and sets them side by side with the variance.

      The one subtle rule — what "the same period last year" means — stays in
      the period engine (`sameTimeLastYear`), not re-derived in SQL, the same
      discipline that keeps `venue_date` from existing twice. Both comparison
      columns are clipped to how far the current period has run: an eighteen-
      day month is compared against the first eighteen days of the month
      before, not a whole finished month, which would read as a collapse that
      is really just the calendar. That clipping took the demo's "vs previous"
      from a misleading −43% to a fair −13%.

      `financial_summary` is invoker-rights over a `security_invoker` view, so
      a reader with REVENUE but not PAY sees revenue and a blank labour line;
      money-readers only, scoped to the active venue. Proved by 10 checks in
      `supabase/tests/75_*.sql`, two verified by breaking the function —
      averaging the daily averages instead of weighting by covers (16,667 vs
      15,000), and dropping the venue scope (another venue's takings leak in).
      The range assembly and variance are 8 unit tests in
      `financial-compare.test.ts`.

- [ ] **The demo has revenue but no costs, so every financial report reads
      100% margin.** *Half done (2026-11-22):* `seed_financials.sql` posts pay
      rates and clock-ins, so labour, payroll, productivity and labour against
      revenue are real. **Cost of goods is still empty**, on purpose: valuing
      usage needs a per-stock-unit cost the demo has for 9 of 361 products.
      *Re-checked 2026-12-06:* the unit is not the obstacle — for 3,360 of
      3,402 theoretical-usage lines the usage unit is the unit
      `nett_price_per_unit` is quoted in. Three things are: the menu mix
      (Apr–Jun 2025) does not overlap the takings (Sep–Dec 2026); it is food
      only, so the bar would stay uncosted; and every USAGE movement draws
      stock down, so costing 70 days of usage against 80 receipts drives
      every product negative on the inventory and stocktake screens. Doing
      it properly means seeding matching purchases too, which moves the AP
      and supplier reports. Its own piece. Found building the above. 250 takings over 70 dates, but
      zero clock-ins (no labour cost) and zero usage movements (no cost of
      goods) — `labour_cost_daily` and `cost_of_goods_daily` are empty, so
      `unit_profit_daily` shows revenue, no cost, and gross profit equal to
      revenue. The reporting is correct; the demo does not exercise the cost
      side. **Next:** a `seed_financials` that posts pay rates, clock-ins
      against the shifts, and usage from `sales_usage_theoretical`, so cost of
      goods, labour-against-revenue, profit-by-outlet and the new comparison
      all show a real P&L.

## Simphony plan: four reports' worth of questions, and the dashboard's next step (#36)

- [x] **R1 Sales variance, R2 by weekday, R4 posting calendar** (0141, test 80,
      15 checks). A day against the same weekday 7 and 364 days before; seven
      weekday rows averaged over the days that traded; every date marked
      POSTED, PARTIAL, MISSING, FUTURE or NO_OUTLETS. Three Reports tabs.
- [x] **D2 Sales against the forecast** (0142, test 81, 9 checks,
      mutation-tested). Fifteen days of posted beside forecast on the
      dashboard, money-readers only. Days nobody posted are left out of the
      pace rather than counted as nothing; different outlet sets and thin
      forecasts say so. Browser-checked with live data.
- [x] **D4 Drill-through.** Every money-card line and the forecast card open
      the report that explains them over the same period
      (`/reports?tab&from&to`). Unknown tabs and bad dates fall back to the
      default. Two keyboard-suite tests, which CI runs.
- [x] Every report exports through the shared CSV / PDF / Word / Excel menu.
- [x] "last handover <date>" on the unit tiles is the seed's real today, so
      the visual suite now masks it like today's date. Before this, the
      dashboard baselines would fail on any day other than the one they were
      taken.
- [x] **D3 customisable dashboard and L1 report library**, built together on
      one table, `screen_layouts` (0143, test 82, 13 checks, mutation-tested):
      a role's default (written by whoever may write Admin) or a person's own;
      nobody reads another's; a layout never grants anything, since every tile
      and report keeps its own gate. Dashboard: Customise, Save for me, Use
      the default, Save as a role's default. Reports: find, browse by
      category, pin to My reports, arrange. Keyboard-suite tests for both.

## Programme P0: a safe first deployment

The working list is `docs/IMPLEMENTATION_CHECKLIST.md`. The detail is there.

- [x] DEPLOY.md is true again. It has a production order (§0) and an
      Operations section. A readiness sheet lists every setting and secret
      by name.
- [x] A crash shows a way out, not a blank page. Every crash passes through
      one scrubbed function, ready for an error-reporting provider.
- [x] The "sample data" banner is tested. A deployment is smoke-tested by
      script, and CI runs the same checks.
- [x] Backup and restore rehearsed: a dump of staging restored with every row
      count identical (`docs/RUNBOOK_BACKUPS.md`).
- [ ] Waiting on the owner: an error-reporting provider (P0.5), and the
      Vercel production variables (P0.8).

## Programme P1: accounting and accounts payable

- [x] Decided: CCOS exports to an accounting package and keeps no ledger
      (`docs/DECISIONS.md`).
- [x] AP ageing counts days by the venue's calendar (0144).
- [x] Every invoice line knows its account, or says which one it is missing.
      An approved invoice exports once, as a balanced journal; only a failed
      export is tried again (0145, Purchasing → Accounting).
- [ ] Waiting on the owner: Xero or QuickBooks, and a sandbox (P1.5).

## Programme P2: POS

- [x] A till's export file is imported from the Takings tab. Every row is
      checked first, and one bad row refuses the file with the reasons. The
      same file is never read twice, and a day typed by hand is never
      overwritten (0146, `docs/POS_IMPORT_CONTRACT.md`).
- [x] The dish sales import refuses the same file twice.
- [ ] Waiting on the owner: which POS, and API access for a live adapter
      (P2.5).

## Programme P3–P5 (first pass)

- [x] SevenRooms: its API is open only to approved partners, and nothing
      public says what may be read (`docs/SEVENROOMS.md`). No guest schema
      is guessed at.
- [x] A room is sellable only after a passing inspection. A direct update
      can no longer skip one (0147).
- [x] Rota:
      - availability is read in the venue's hours;
      - staff can take open shifts from the portal;
      - swaps tell a manager;
      - overtime against the contract is flagged (0148,
        `docs/WORKFORCE_GAPS.md`).

## Programme P5.2, P6, P7.1

- [x] Recruitment: a candidate moves from an approved request to employee
      only through decisions a person makes. Rejections carry a reason.
      Personal data is cleared on hire and erased after the retention period
      (0149).
- [x] Approval limits say they are placeholders until the venue sets them
      or confirms them (0150).
- [x] An order goes to the supplier only once it is approved, and the screen
      says what was actually sent (0151). This also fixes approvals made from
      the app, which had been refused for lack of a venue.
- [x] Failed messages are listed in Settings → Messaging with a Retry button
      (0152).
- [x] A demo venue says so on every screen. An owner removes the invented
      figures in one action that cannot reach real ones (0153).
- [x] Settings → Integrations shows every integration's state, last
      activity and errors, and never a key (0154).
- [x] Scheduled reports: profit and labour, daily, weekly or monthly, in the
      venue's hours. Each run renders as its author and is kept as a CSV,
      announced in the app. External delivery waits on channel keys (0155).
