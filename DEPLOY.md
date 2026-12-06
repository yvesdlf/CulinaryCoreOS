# Deploying CulinaryCoreOS

The app is a static front end talking to Supabase. There is no server of our
own, so deployment is two things: a Supabase project, and somewhere to serve
the built files.

**What has been run.** A staging project, `culinarycoreos-staging`
(ap-southeast-1), was built from this file:

- the migrations were pushed with `supabase db push`, and every push since
  has been checked with `--dry-run` first;
- the database suite was run against it (§1) at migration 0121, which is how
  0122 and 0123 were found. This repository has no record of a run since.
  **Do not simply rerun it**: its teardown deletes `T-%` rows, and staging
  now holds the seeded catalogue. Take a dump first
  (`docs/RUNBOOK_BACKUPS.md`), or run it against a staging copy;
- the first owner signed up, and the probe rows were removed afterwards;
- a backup was dumped from it and restored elsewhere
  (`docs/RUNBOOK_BACKUPS.md`).

Production has not been created. Every setting and secret a deployment
depends on is listed, by name only, in `docs/DEPLOY_READINESS.md`.

**What is already connected.** A Vercel project, `culinary-core-os`, is
linked to this repository. It builds every pull request from `vercel.json`
(§3). Its previews sit behind Vercel's Deployment Protection.

## 0. A first production deploy, in order

1. Create the production Supabase project. Choose the region with care (§1).
2. Before any push, take a dump of anything that already exists
   (`docs/RUNBOOK_BACKUPS.md` §2).
3. Run `supabase db push --linked --dry-run`. It must list exactly the
   migrations you expect. Then run `supabase db push --linked`.
4. Set the auth settings (§1): **Confirm email** on, the site and redirect
   URLs, and SMTP.
5. Set the function secrets that are needed (`docs/DEPLOY_READINESS.md`).
6. The first owner signs up. Run `bootstrap_catalogue.sh` into that
   organisation (§2).
7. Set `VITE_SUPABASE_URL` and `VITE_SUPABASE_ANON_KEY` for Production in
   Vercel. Then deploy `main`.
8. Run `apps/web/scripts/smoke-deployed.sh https://<production-domain>`, with
   that deployment's `VITE_SUPABASE_URL` and `VITE_SUPABASE_ANON_KEY`
   exported. The script refuses to run without them. All five checks must
   pass:
   - the page loads with no errors under the CSP;
   - the security headers are served;
   - a deep link opens the app;
   - no sample catalogue is showing;
   - a signed-out caller reads nothing.
9. Record the backup plan and the date in `docs/RUNBOOK_BACKUPS.md`.

The suite in §1 runs on staging only. **Never point it at production.**

## 1. Supabase project

Create **two** projects: staging and production. Choose the region with care —
it cannot be changed afterwards, and it decides where staff data lives. Then,
from the repository root, against each:

```bash
supabase link --project-ref <your-project-ref>
supabase db push
```

`db push` applies `supabase/migrations/*.sql` in order and records which have
run. The chain rebuilds a complete schema from empty, and that is checked on
every push, so a failure here is a connection or permission problem rather than
a broken migration. `pg_cron` and `pg_net` are created by migrations 0069 and
0076; no dashboard step is needed for them.

Then prove the controls survived the trip — **on staging only**:

```bash
CCOS_ALLOW_REMOTE_TESTS=1 ./supabase/tests/run.sh "$STAGING_DATABASE_URL"
```

`$STAGING_DATABASE_URL` is the **session pooler** string, not the direct one:

```
postgresql://postgres.<ref>:<password>@aws-0-<region>.pooler.supabase.com:5432/postgres
```

The direct host the dashboard shows first, `db.<ref>.supabase.co`, is IPv6-only
on projects created recently and will not resolve from most networks —
`could not translate host name`, which reads like a typo rather than a missing
AAAA record. The region in the pooler host is the project's own, and the `aws-0`
prefix is part of it: `aws-1-ap-southeast-1` answers but rejects the tenant.

This step was documented long before it was run. The first time anybody ran it,
121 migrations in, it found 19 failures that had never once been red in CI —
see 0122 and 0123, and `63_the_privilege_boundary.sql`, which exists so the
next occurrence is caught rather than reasoned about. **A green CI run says
nothing about a hosted project.** The suite has to be pointed at one.

They are the same checks CI runs, and running them against a hosted database
is the only way to know it enforces what the local one does — a migration that
applies is not the same as a trigger that fires. **Never point `run.sh` at
production.** Its fixtures create a test venue and users, and its teardown
deletes recipes, products and stock history by name pattern (`T-%`), which on a
real venue includes things like "T-Bone Steak". The script refuses any host
that is not local unless told it is staging.

### What never goes near production

```text
supabase/seed.sql               a demo owner whose password is in this repository
supabase/seed_catalogue.sql        starts by truncating every venue's catalogue
supabase/seed_sample_sales.sql  three months of invented sales
supabase/tests/run.sh           writes and deletes rows (see above)
```

An earlier version of this file told people to load the first two into the
hosted database. That would have created an owner account anybody who reads
this repository can sign into. If a hosted project was ever seeded that way,
run `supabase/purge_sample_data.sql` there, which now deletes that user, and
treat its sessions as compromised.

### Auth settings on the hosted project

In **Authentication → Sign In / Providers → Email**, turn **Confirm email**
on. A staff record is linked to an account only once that account's address is
confirmed (0078); with confirmation off, an address is confirmed the moment it
is typed, and whoever types a colleague's work email first becomes them.

## 2. First user, then the catalogue

The first person to sign up becomes the owner of a new organisation. Sign up,
then load the catalogue into **that** organisation:

```bash
supabase/bootstrap_catalogue.sh "$DATABASE_URL" <organisation-id>
```

It reads the same generated rows as `seed_catalogue.sql` but never truncates,
writes only into the organisation you name, creates no logins, and leaves any
row that already exists alone, so running it twice changes nothing. Find the
organisation id with `select id, name from organizations;`.

Then invite colleagues from Settings.

Approvals need at least two people. Nobody may approve their own requisition
or their own leave, whatever their role, so a single-user installation cannot
exercise those controls at all. Settings says so on screen.

## 3. Front end

`apps/web/dist` is a static bundle and any static host serves it. It needs one
thing from the host: a rewrite sending every path that is not a built asset to
`/index.html`, or client-side routes 404 on reload.

### On Vercel, which is already connected

`vercel.json` at the repository root sets the install and build commands, the
output directory and that rewrite. Two things still have to be done in the
Vercel dashboard, because they are account settings rather than repository
settings:

1. **Root Directory must be the repository root**, not `apps/web`. A root
   directory of `apps/web` means `vercel.json` is never read and the workspace
   cannot be installed from there.
2. **Two environment variables**, for Production and Preview:

   ```
   VITE_SUPABASE_URL       https://<ref>.supabase.co
   VITE_SUPABASE_ANON_KEY  <anon key>
   ```

   Without them a **production** build fails, saying which is missing. A
   preview build still succeeds and runs on the mock catalogue — a deployment
   that looks fine and saves nothing was the failure mode to watch for here,
   and `vite.config.ts` now turns it into a red build where it matters.

### Anywhere else

```bash
VITE_SUPABASE_URL=https://<ref>.supabase.co \
VITE_SUPABASE_ANON_KEY=<anon-key> \
pnpm --filter web build
```

The anon key is meant to be public. Every table is protected by row-level
security, and the key alone grants nothing without a session. The service role
key must never reach the browser and is not used anywhere in this codebase.

## 4. Before real data

```bash
psql "$DATABASE_URL" -f supabase/purge_sample_data.sql
```

Removes the invented sales, sample employees, test purchasing documents and
demonstration stock. Leaves the ingredient and recipe catalogue alone.
Followed as written, production never received any of these. This is for a
database that did — a local stack promoted to real use, or a hosted project
seeded before §1 said not to. It also deletes the demo owner from `seed.sql`.

## 5. Still to decide

These are known gaps rather than oversights, and each changes behaviour:

- **Which EU member state.** `organizations.reduced_vat_percent` is null, so
  everything is taxed at the 21% standard rate. Most member states reduce the
  rate on restaurant food, which makes 21% too high on every food line.
- **Approval thresholds.** Seeded at 5.000.000 for ADMIN and 25.000.000 for
  OWNER. These are placeholders, not a finance policy.
- **Sending things.** Marking a purchase order "ordered" transmits nothing;
  an invitation is not emailed. Both need a channel choosing.
- **Payment.** Invoices reach "approved for payment" and stop. Execution
  belongs with an AP or bank provider by design.

## 6. Operations

- **Crashes.**
  - A page that throws shows a way out: reload, or go to the dashboard.
    The sidebar stays usable, and moving to another page clears the error.
  - A crash of the whole app shows the same screen.
  - Every crash, uncaught error and unhandled promise goes through
    `apps/web/src/lib/error-reporting.ts`. It removes email addresses,
    tokens and long numbers first.
  - **No error-reporting provider is connected yet**, so crashes only reach
    the browser console. When one is chosen, it plugs in to that one file.
- **Backups.** See `docs/RUNBOOK_BACKUPS.md`. The platform's backups depend
  on the plan. A logical dump was taken from staging and restored elsewhere
  on 2026-12-06, and every row count matched.
- **Migrations in CI.** CI rebuilds the schema from empty and runs the
  database suite on every pull request. It does not reach staging, because
  that would need a database credential stored in GitHub, and none has been
  approved. Pushing to staging stays a manual step, always preceded by a
  `--dry-run`.
- **Smoke test.** `apps/web/scripts/smoke-deployed.sh <url>` checks a
  deployment. CI runs the same checks on every pull request, against the
  production build served with the production headers.
