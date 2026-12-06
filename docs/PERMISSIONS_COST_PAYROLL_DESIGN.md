# Cost, supplier-price and payroll isolation: proposed design

Status: **proposed, not applied.** Written 2026-12-07 from an inspection of
the branch `feat/p7-3-scheduled-reports` (migrations up to 0155). Nothing
below is applied until the two approvals at the end are given.

## 1. What exists

- **Permissions are sections, not a permission table.** `app_sections` lists
  19 areas. `member_access` gives a member a level (`NONE`, `READ`, `WRITE`)
  per section, and optionally per business unit (0036, 0062).
  `auth_section_level` resolves it: an OWNER always gets `WRITE`; otherwise
  the best grant for the venue or the unit; otherwise `NONE`.
- **The "permission seed" is the `seed_member_access` trigger.** It runs when a
  member joins:
  - ADMIN gets `WRITE` on every section.
  - CHEF gets `WRITE` on every section except `ADMIN` (`NONE`) and
    `PARAMETERS` (`READ`).
  - VIEWER gets `READ` on every section except `ADMIN` and `HR_CASES`.
  - `PAY` is `NONE` for every role (0064).
  - A new section is therefore **not** default-deny: the loop gives it to
    CHEF and VIEWER unless the trigger names it.
- **Roles:** `org_role` is `OWNER`, `ADMIN`, `CHEF`, `VIEWER`. There is no
  cook role. Staff who are not members use the staff portal as employees.
- **Payroll already has its own tables, gated on `PAY`:** `pay_rates`,
  `payroll_runs` and `payroll_lines` (0064, 0114), and `labour_cost_daily`.
  Missing:
  - a staff member cannot read their own payslip;
  - a run goes from `DRAFT` to `EXPORTED` with no approval, so there is no
    separation of duties;
  - reads are not audited;
  - the write policies on `payroll_runs` and `payroll_lines` test *read* on
    `PAY`. The section guard trigger still requires `WRITE`, so this is not
    a hole today, but the policy does not say what it means.
- **Membership:** the rules are in the `organization_members_guard` trigger
  (0024, 0081): owners and admins only, no self-change, only an owner makes an
  owner, never remove the last owner. However, `authenticated` holds
  `INSERT`/`UPDATE`/`DELETE` on `organization_members` and
  `organization_invitations`, and the client updates and deletes members
  directly (`data/people.ts`). `accept_invitation` and `handle_new_user` are
  security definer, so revoking the client's write grants does not break
  sign-up.
- **Cost data sits in ordinary columns on shared tables** (§3). The catalogue
  loads with `select("*")`. The realtime publication (0127) sends **whole
  rows** of `products`, `recipes` and `sub_recipes`, cost columns included.
- **The Cost Engine** (`engine/cost-engine.ts`, `cascade.ts`, `pnpm recost`)
  is pure code. It runs in the browser on prices that the data layer has
  loaded, and the totals are written back to the recipe rows.
- **17 views and 9 security-definer functions** return price or cost
  columns (§4).
- **The SRS (DOC1 §4.15, USR-FUNC-002) has two separate permissions:** "View
  recipe costs" (Exec Chef yes, Line Cook no) and "View supplier prices"
  (Exec Chef no, Purchasing yes).

## 2. Decisions taken (reversible)

1. **Three new sections**, default-deny for every role except OWNER:
   - `COSTS` (recipe and ingredient cost);
   - `SUPPLIER_PRICES` (what suppliers charge);
   - `PAY_APPROVE` (approving a payroll run).

   The payroll permissions map onto existing levels:

   | Payroll permission | How it is granted |
   |---|---|
   | View own | Not a grant. Every employee reads their own lines of an approved run through `my_payslips()`. |
   | View all | `PAY` = `READ` |
   | Edit | `PAY` = `WRITE` |
   | Approve | `PAY_APPROVE` = `WRITE`. Approval is refused for the person who built the run. |

   `access_level` keeps its three values, because the `max()` rule and the
   `= 'WRITE'` checks depend on that order.
2. **New members:** the seed gives `NONE` on `COSTS`, `SUPPLIER_PRICES`, `PAY`
   and `PAY_APPROVE` to every role except OWNER. An owner or admin grants them
   per person, as `PAY` is granted today.
3. **Existing members are backfilled to match the SRS,** so nobody loses
   access on the day of the migration without a reason:
   - ADMIN gets `COSTS` and `SUPPLIER_PRICES`;
   - CHEF gets `COSTS` only.

   **Behaviour change:** chefs lose supplier buying prices (SRS: Exec Chef
   "View supplier prices: No"). An owner can grant them back per person.
4. **A cook is a VIEWER** with no `COSTS`, no `SUPPLIER_PRICES`, no `PAY` and
   no `PURCHASING`. It is a VIEWER role with a grant preset, so it is
   reversible. VIEWER stays read-only. See approval B for the alternative.
5. **Salary figures in hiring** (`candidate_offers.monthly_salary`,
   `hiring_requests.estimated_monthly_cost`) count as payroll. They are shown
   only with `PAY` = `READ`, so a chef with `PEOPLE` cannot read them.
6. **Payroll:**
   - Approval is added as columns on `payroll_runs` (`approved_at`,
     `approved_by`, `approved_by_email`), not as a new enum value.
     `export_payroll_run` refuses an unapproved run.
   - **Audited reads:** direct `SELECT` on `payroll_lines` and `pay_rates` is
     revoked from `authenticated`. Reads go through security-definer RPCs
     (`payroll_lines_for(run)`, `my_payslips()`, `pay_rates_for(...)`). Each
     call writes one row to a new `payroll_read_log` (who, what, which run or
     employee, how many rows, when). A row-level policy cannot write a log,
     so this is the only way to audit a read.
   - The write policies are corrected to test `WRITE`.
7. **Membership goes through server-side functions:** `invite_member`,
   `revoke_invitation`, `set_member_role` and `remove_member`. They are
   security definer, so the existing guard trigger still applies its rules
   with the caller's identity. `INSERT`/`UPDATE`/`DELETE` on
   `organization_members` and `organization_invitations` is then revoked from
   `authenticated`.
8. **UI:**
   - Cost columns and cost panels are hidden without `COSTS`.
   - Buying prices are hidden without `SUPPLIER_PRICES`.
   - Save is hidden or disabled without `WRITE` (existing
     `useCanWriteSection`).
   - A permission-denied state uses the existing empty-state components and
     tokens.
   - Hiding is not authorisation (Design Bible §14.7, quoted in
     `UI_REVIEW.md`): every hidden thing is also refused by the database.

## 3. Cost and price columns, by class

| Table | Columns | Class |
|---|---|---|
| recipes | total_cost, total_cost_with_margin, gross_contribution_margin, food_cost_percent, total_cog, gross_profit, gross_profit_percent, waste_amount, inflation_amount | COSTS |
| recipes | menu_price, price_incl_vat, price_excl_vat, price_incl_tax, waste_percent, inflation_percent, tax_percent | not sensitive (the menu price is public; the percents are kitchen settings) |
| recipe_lines | cost_per_unit, line_cost | COSTS |
| sub_recipes | total_cost, cost_per_unit, security_margin_percent | COSTS |
| sub_recipe_lines | cost_per_unit, line_cost | COSTS |
| products | nett_price_per_unit, gross_price_per_unit | COSTS (the costing basis a chef needs; see note) |
| products | buying_price_per_pack, buying_price_per_unit | SUPPLIER_PRICES |
| product_suppliers | pack_price, price_per_unit, price_updated_on | SUPPLIER_PRICES |
| supplier_prices, contract_prices | whole table | SUPPLIER_PRICES, in addition to their section |
| rfq_quotes, requisition_lines, purchase_order_lines, goods_receipt_lines, supplier_invoice_lines, supplier_return_lines | whole documents | PURCHASING, as today. The cook preset has none |
| stock_movements | unit_cost | COSTS |
| pay_rates, payroll_runs, payroll_lines | whole table | PAY |
| candidate_offers.monthly_salary, hiring_requests.estimated_monthly_cost | column | PAY |
| meters.cost_per_unit, assets.purchase_cost, menu_items.selling_price | | not in scope (utilities, assets, public menu) |

Note: a nett price per unit lets a reader estimate the buying price, because
nett = buying ÷ yield. The SRS gives the Exec Chef recipe costs, and a recipe
cost is that number multiplied by a quantity, so the two cannot be separated
for a chef who costs recipes. This is stated so that nobody believes
otherwise.

## 4. Readers that must change

- **Invoker views:** cost_of_goods_daily, food_cost_variance,
  landed_cost_ready, menu_item_pricing, pour_cost, product_landed_cost,
  product_supplier_options, production_usage_actual,
  receipt_line_landed_cost, rfq_comparison, stocktake_variance,
  supplier_price_history, unit_overview, unit_profit_daily, venue_overview.
  These join the side tables. A reader without the section gets null costs.
- **Supplier-portal views:** portal_order_lines and portal_rfq_lines. The
  supplier sees their own prices, which is unchanged.
- **Definer functions:** allocate_receipt_charges, apply_supplier_price,
  contract_price_for, default_receipt_line_price,
  derive_product_supplier_price, post_supplier_return, set_supplier_price_org,
  submit_quote, sync_preferred_supplier. Each one gets an explicit
  `can_read_section` check where it returns a price to the caller. Where it
  only writes, it stays as is.
- **Client:** `data/catalogue.ts`, `data/mappers.ts`, the recipe and
  sub-recipe editors, `cascade.ts`, `scripts/recost-catalogue.ts`, the food
  cost and menu engineering pages, and `lib/recipe-sheet.ts` and
  `lib/venue.ts`, which put costs into prints and Assistant context.

## 5. Mechanism: side tables (recommended)

The cost columns move to 1:1 side tables, each keyed by the parent's id and
carrying the parent's `org_id`:

- `recipe_costs`, `recipe_line_costs`, `sub_recipe_costs`,
  `sub_recipe_line_costs`;
- `product_costs` (nett and gross per unit) and `product_buying_prices`;
- `stock_movement_costs`.

Each side table has:

- RLS: read requires the parent's own read rule **and**
  `can_read_section('COSTS' | 'SUPPLIER_PRICES', org_id)`;
- write requires the parent's write rule **and** the same section;
- `revoke ... from anon`, the section guard, and `set_org_id`;
- no entry in the realtime publication. The client refetches them when the
  parent row changes.

**Why not column grants with gated views.** Column privileges belong to a
database role, and every member connects as `authenticated`. A cook and a
chef cannot be told apart that way. Revoking the columns from `authenticated`
would:

- break every `select("*")`;
- break all 15 invoker views, for owners too;
- still send the columns over realtime.

Masking views with definer rights would have to copy every row rule of the
base tables, which is how a policy gets widened by mistake.

**The Cost Engine is unchanged.** It stays a pure function of its inputs, and
its unit tests and the COGS golden master do not move. The data layer merges
the side-table rows into the same model before it calls the engine, and
splits them on save. A member who may edit recipes but has no `COSTS` saves
the lines without costs. The recipe is then marked `cost_stale`, and the next
holder of `COSTS` to load it, or `pnpm recost`, fills the costs in. Under the
SRS defaults every recipe editor holds `COSTS`.

### Phases

| # | Migration | What it does | Undo |
|---|---|---|---|
| 1 | 0156 | The new sections, the seed change and the backfill (§2.1–2.3) | Delete the rows; restore the old seed |
| 2 | 0157 | Side tables, backfilled from the base columns. Triggers keep both in step while readers move | Drop the side tables |
| 3 | 0158 | Views, definer functions and client read the side tables. The base cost columns stay but are no longer read | Point the readers back |
| 4 | 0159 | **Drop the base cost columns.** Only from here does a direct query on `recipes` stop returning costs, and realtime stop sending them | The data is kept in the side tables. Undoing it means re-adding the columns and copying back, a new migration rather than a rollback |

Payroll (§2.6) and membership (§2.7) are 0160 and 0161. Neither moves data.

## 6. Tests

- **Database, using the existing `t.*` harness** (the pgTAP equivalent):
  - one member per role, created through the real insert path, so that the
    seed trigger sets the defaults: OWNER, ADMIN, CHEF, VIEWER (cook preset),
    and a portal staff member;
  - for each: recipes, recipe costs, product costs, buying prices, supplier
    prices, purchase orders, pay rates, payroll runs and lines, own payslip;
  - each read both directly on the table and through every view in §4;
  - a second organisation for cross-tenant reads, all of which must return
    nothing;
  - an audit row for each payroll read;
  - approval refused for the builder of a run; export refused before
    approval;
  - the membership functions keep every guard rule, and direct writes are
    refused.
- **Unit:** the permission helpers and the mapper's merge and split of cost
  rows.
- **Browser:** a VIEWER and a cook never see Save or cost columns on recipes,
  sub-recipes, products, food cost and menu engineering. The spec is added to
  the list in `ci.yml`.
- **Cost Engine:** the existing unit tests and the COGS golden master,
  unchanged.
- **Visual:** new baselines from the pinned container for any of the five
  snapshot screens that change.

## 7. Approvals needed before anything is applied

- **A. Phase 4: drop the cost columns from `recipes`, `recipe_lines`,
  `sub_recipes`, `sub_recipe_lines`, `products` and `stock_movements`.**
  This is the step that cannot be rolled back. Without it the acceptance
  criterion "a cook cannot read cost by querying the database directly" is
  not met.
- **B. The cook role.**
  - **Recommended:** cook = VIEWER plus the grant preset (§2.4). It is
    reversible.
  - **Alternative:** add `COOK` to `org_role`. Postgres cannot remove an enum
    value, so that cannot be undone.

## 8. Notes on the Design Bible

The Design Bible is not in this repository. It is cited by section number in
code comments and in `UI_REVIEW.md`. The names "Midnight Atelier" and "Paper
Mode" appear nowhere in the code: the app has a dark and a light theme in
`index.css`. The UI work will use the existing components and tokens in both
themes. Proposed update: add the Bible, or its token and permission sections,
to `docs/`, so that it can be checked against the code.
