# Plan: a Simphony-grade dashboard and report library for CCOS

Derived from `docs/research/simphony-vs-ccos.md`. Covers only the gaps that are
buildable with data CCOS already has — no POS feed, no owner decision needed.
Each item is sized like the six reports that came before it: migration +
invoker-rights function + database test (proved by breaking it) + data layer +
UI + browser verification + PR. Run as the GSD loop; ship means a PR.

Blocked gaps (daypart, per-employee sales, voids/discounts/tenders, loyalty,
gift cards, multi-currency) are **not** here — they are owner decisions and
most are the queued P2 POS brief. See §4 of the comparison.

## Gate (must clear first)
- [x] ~~The six report PRs (#23–#28) and the two fixes merge to `main`.~~
      **Cleared 2026-11-30:** #23–#32 merged; main green since #34. This
      needs the `git push --force-with-lease` the owner must authorise. Every
      item below extends the dashboard or the Reports page the reports stack
      builds, so building before the stack lands means rebasing onto sand.
      **Nothing below starts until main carries the reports.**

## P0 — The dashboard (the owner's stated focus)
- [x] **D1 Comparison tiles.** *Shipped as #31's money card* — any period
      against the one before and the same period a year ago, with variance.
      Note: for "Today" the previous period is yesterday, not the same
      weekday last week; R1 below covers that comparison. Net sales, gross profit, cost of goods as
      *today vs same-day-last-week vs same-day-last-year, with variance %*.
      Reuse the period engine's `sameTimeLastYear`. New `overview_comparison`
      view or RPC; a `ComparisonTile` component; place on the dashboard.
- [x] **D2 Forecast tiles.** *Shipped in #36: `sales_pace` (0142) and the dashboard card under the money card.* Net-sales pace (last 7 / next 7 days) from
      `daily_forecasts`, actual-vs-forecast overlaid, current trading period
      marked. Hand-rolled SVG like `trend-chart.tsx` (no new chart dep).
- [x] **D3 Customisable dashboard.** *Shipped: `screen_layouts` (0143), role default or personal layout, Customise on the dashboard.* Role-default tile set + per-person
      override and ordering, mirroring Simphony's Role/Person model and CCOS's
      own `member_access` section model. A `dashboard_tiles` registry +
      `member_dashboard` preference, gated so a tile a reader can't see never
      renders. This is the frame D1/D2 live in; design it before building them.
- [x] **D4 Drill-through.** *Shipped in #36: money-card lines and the forecast card open `/reports?tab&from&to`; the unit tiles keep their own links (requests, handover).* Each tile links into the matching Reports tab with
      the period pre-set — the "Run Daily Operations" pattern.

## P1 — Net-new reports (slot into the existing Reports page)
- [x] **R1 Sales Variance** *Shipped in #36 (`sales_variance`, 0141; Variance tab).* — net sales for a date vs previous week vs previous
      year with variance. Native period-engine output; invoker-rights RPC.
- [x] **R2 Sales / Service by Weekday** *Shipped in #36 (`sales_by_weekday`, 0141; Weekdays tab).* — takings and covers by weekday and
      daypart-where-available; "which days make money".
- [x] **R3 Labour pack** *Mostly shipped as #32's Payroll and Productivity
      tabs* (hours and pay per person, gated on Pay). Not built: a live
      clock-in status view.
      Original: — Clock-in status, Time-card summary (hours & pay by
      job code), Payroll summary, from rota/shifts/clock-ins/pay rates. Gated
      on Pay for the money columns.
- [x] **R4 Posting Calendar** *Shipped in #36 (`posting_calendar`, 0141; Posted tab).* — red/green calendar of which business dates have
      posted takings/sales; a data-health view in the honest-caveats spirit.

## P2 — The library (reorganises, build last)
- [x] **L1 Report library** *Shipped: search, categories, My reports pins with role curation, on the same `screen_layouts`.* — lift the 14 hardcoded Reports tabs into a
      searchable, categorised list with per-role curation and personal
      favourites; "My Reports" = the subset a role/user has added. Same
      Role/Person shape as D3, so share it.

## Definition of done (every item)
Works through the UI and the database; permissions enforced in the database,
not the screen; a test that fails when the control is broken; tsc + lint +
unit + database + build pass; the comparison tile's arithmetic asserted in
full (not against itself); browser-verified; `docs/PROGRESS.md` updated.

## Parallelism (for the agent fan-out, once the gate clears)
D3 is the spine and D1/D2/D4 and L1 all depend on its shape — it is sequential
and first. Once D3's registry exists, D1, D2 and R1–R4 are independent of each
other and can run in parallel (separate migrations, separate Reports tabs or
tiles, no shared files beyond the registry). L1 comes after, since it
reorganises the Reports page the R-items extend.
