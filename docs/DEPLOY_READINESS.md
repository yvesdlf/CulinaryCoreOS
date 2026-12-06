# Deployment readiness sheet

P0.2 of `docs/IMPLEMENTATION_CHECKLIST.md`. It lists every setting and secret
a deployment depends on: where each is set, who sets it, and how to check it.
**It lists names only. No value belongs in this file or anywhere in the
repository.**

## Vercel (project `culinary-core-os`)

| Setting | Where | Who | Check |
|---|---|---|---|
| Root Directory = repository root | Settings → Build and Deployment | owner | `vercel.json` is read: the build log shows `pnpm --filter web build` |
| `VITE_SUPABASE_URL` (Production, Preview) | Settings → Environment Variables | owner | A production build fails without it (`vite.config.ts`) |
| `VITE_SUPABASE_ANON_KEY` (Production, Preview) | same | owner | same |
| Deployment Protection on previews | Settings → Deployment Protection | owner | `apps/web/scripts/smoke-deployed.sh <preview-url>` exits 2 without a bypass secret |
| Protection Bypass for Automation (optional) | same | owner | Export it as `VERCEL_AUTOMATION_BYPASS_SECRET` before running the smoke test |

The anon key is public by design. **The service-role key never goes into
Vercel**; nothing in the web app uses it.

## Supabase (staging, then production)

| Setting | Where | Who | Check |
|---|---|---|---|
| Region | chosen at creation; it cannot change | owner | It decides where staff data lives |
| Database password | Project Settings → Database | owner | Kept in a password manager, never in the repo or shell history |
| Migrations applied | `supabase db push --linked` | developer | `supabase db push --linked --dry-run` says "Remote database is up to date" |
| Confirm email **on** | Authentication → Sign In / Providers → Email | owner | Without it, typing a colleague's work email makes you them (0078) |
| Site URL and redirect URLs | Authentication → URL Configuration | owner | Must be the Vercel production domain; sign-up email links land there |
| SMTP sender | Authentication → Emails → SMTP | owner | The built-in sender is rate-limited and not meant for production |
| Backups / PITR | Database → Backups | owner | Record the plan in `docs/RUNBOOK_BACKUPS.md` §1 |
| `pg_cron`, `pg_net` | created by migrations 0069 and 0076 | — | `select jobname from cron.job` lists the three timers |

## Function secrets (`supabase secrets set …`)

| Name | Used by | Needed for |
|---|---|---|
| `AI_KEY_<PROVIDER>` (for example `AI_KEY_GEMINI`, `AI_KEY_ANTHROPIC`) | `functions/ai-proxy` | The platform AI key. Optional: venues may bring their own key |
| `SUPABASE_URL`, `SUPABASE_ANON_KEY` | `functions/ai-proxy` | Set by the platform automatically |

## Secrets kept in the database

| Table | What | Set by |
|---|---|---|
| `message_channel_secrets` | The auth header for each outbound message channel. Readable only by the outbox worker (0078) | An admin, from Settings → Messages, once a channel provider is chosen |
| `message_endpoint_origins` | The allow-list of hosts the outbox may call | Migration only |

## Not configured yet (and the app says so)

- **Error reporting provider.** Crashes go through `lib/error-reporting.ts`
  and only reach the console until one is chosen (checklist P0.5).
- **Message channel.** Purchase orders and invitations are not sent anywhere
  (checklist P6.2, P7.2).
