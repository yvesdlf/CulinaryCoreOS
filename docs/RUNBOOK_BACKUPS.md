# Backups and restore — runbook

P0.6 of `docs/IMPLEMENTATION_CHECKLIST.md`. Two lines of defence, and the
second has been rehearsed.

## 1. The platform's backups (first line)

Supabase takes daily backups on paid plans, and Point-in-Time Recovery is an
add-on. **Both depend on the plan**, so check the project's
**Database → Backups** page before go-live and write down here which one is
on:

| Project | Plan | Daily backups | PITR | Checked on |
|---|---|---|---|---|
| staging | _fill in_ | _fill in_ | _fill in_ | |
| production | _fill in_ | _fill in_ | _fill in_ | |

Restoring one of these **replaces the whole project's database**. It is done
from the dashboard by the account owner, never from this repository.

- Never rehearse it on production.
- On staging, it wipes whatever is there. Tell the team first.

## 2. A logical dump you hold yourself (second line)

This is a copy that does not depend on the plan or on the project still
existing. Take one before every migration push to production, and on a
schedule.

```bash
# Session-pooler URL (see DEPLOY.md §1). Read the password from a file and
# never echo it.
export PGPASSWORD="$(tr -d '\n' < <password-file>)"
DB="postgresql://postgres.<ref>@aws-0-<region>.pooler.supabase.com:5432/postgres"

pg_dump "$DB" -Fc -n public -n auth -n supabase_migrations \
  --no-owner --no-privileges -f ccos-$(date +%F).dump
```

- **Use `pg_dump` 17**, because the server is 17. An older client refuses.
- **The dump contains staff personal data.** Store it encrypted, somewhere
  only the people who may see HR records can read. Delete old dumps on the
  same retention as the data itself.
- **What is not in it:**
  - `storage` objects (sick notes, documents, logos). Back up buckets
    separately.
  - The `pg_cron` jobs, which live in the `cron` schema of the `postgres`
    database.
  - Function secrets.

### Restoring the dump

Restore into a **new, empty project**, or a scratch database. Never into the
live one.

```bash
createdb restore_check            # or a fresh Supabase project
psql restore_check -c 'create schema if not exists extensions;
  create extension if not exists "uuid-ossp" schema extensions;
  create extension if not exists pgcrypto schema extensions;
  create extension if not exists pg_trgm schema extensions;'
pg_restore -d restore_check --no-owner --no-privileges ccos-<date>.dump
```

Then, on a real Supabase project:

1. **Re-create the timers.** Re-run the `cron.schedule(...)` statements from
   migrations `0069`, `0070` and `0087` (`chase-unanswered-requests`,
   `drain-outbox`, `drain-storage-deletions`). Re-create the
   `public.scheduled_jobs` view from `0069`/`0087`, because it reads
   `cron.job`.
2. **Re-set the function secrets** listed in `docs/DEPLOY_READINESS.md`.
3. **Restore the storage buckets.**
4. **Compare row counts** against the source (step below). Sign in as a real
   user and open the dashboard.

### Expected output of a good restore

Exactly three errors, none of them about data:

- `schema "public" already exists`: harmless.
- `relation "cron.job" does not exist`, then `public.scheduled_jobs does not
  exist`: the timers view, re-created in step 1.

Any other error means the restore is incomplete. Stop and investigate.

## 3. Rehearsal log

| Date | From | To | Result |
|---|---|---|---|
| 2026-12-06 | staging (PG 17.11, 143 migrations), `pg_dump` 17.10, 2.5 MB, 41 s | scratch database on the local stack | Restored in 1.8 s with exactly the three expected errors. Row counts identical to the source: auth.users 1, organizations 1, recipes 115, products 1106, field_changes 2822, product_suppliers 730, recipe_lines 649, sub_recipe_lines 634, sales_lines 345, daily_takings 250, schema_migrations 143. Scratch database and dump deleted afterwards. |

Rehearse again after any migration that adds a schema, an extension or a
cron job, and at least once a quarter.
