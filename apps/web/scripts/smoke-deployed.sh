#!/usr/bin/env bash
# Smoke-test a deployed CulinaryCoreOS — P0.9 of docs/IMPLEMENTATION_CHECKLIST.md.
#
#   apps/web/scripts/smoke-deployed.sh https://<deployment-url>
#
# Runs tests/production-smoke.spec.ts against the URL: the page renders under
# its CSP with no page errors, the security headers are served, a deep link
# is the app, the sample catalogue is not showing, and (when the Supabase URL
# and anon key, which are required) a signed-out caller reads no rows.
# It signs in as nobody (--no-deps skips the demo sign-in) and writes nothing,
# so it is safe against production.
#
# A Vercel preview is behind Deployment Protection: export
# VERCEL_AUTOMATION_BYPASS_SECRET (Vercel → Settings → Deployment Protection →
# Protection Bypass for Automation) or the test sees Vercel's login page.
set -euo pipefail
url="${1:?usage: smoke-deployed.sh https://<deployment-url>}"
# The signed-out check is the one that proves the database is locked; it must
# run, not skip. Use the deployment's own public URL and anon key.
: "${VITE_SUPABASE_URL:?export VITE_SUPABASE_URL (the Supabase URL of the deployment)}"
: "${VITE_SUPABASE_ANON_KEY:?export VITE_SUPABASE_ANON_KEY (its anon key, public by design)}"
cd "$(dirname "$0")/.."
code=$(curl -s -o /dev/null -w "%{http_code}" ${VERCEL_AUTOMATION_BYPASS_SECRET:+-H "x-vercel-protection-bypass: $VERCEL_AUTOMATION_BYPASS_SECRET"} "$url/")
if [ "$code" = "401" ] || [ "$code" = "302" ]; then
  echo "$url answers $code: it is behind a login (Vercel Deployment Protection?)." >&2
  echo "Set VERCEL_AUTOMATION_BYPASS_SECRET and run again." >&2
  exit 2
fi
E2E_BASE_URL="$url" E2E_NO_SERVER=1 \
  pnpm exec playwright test production-smoke.spec.ts --project=desktop --no-deps --reporter=line
