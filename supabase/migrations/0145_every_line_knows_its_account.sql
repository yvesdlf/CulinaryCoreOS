-- ---------------------------------------------------------------------------
-- Every line knows its account, and nothing is posted twice
-- ---------------------------------------------------------------------------
-- P1.3 and P1.4 of docs/IMPLEMENTATION_CHECKLIST.md, after the decision in
-- docs/DECISIONS.md (2026-12-06): CCOS exports to the venue's accounting
-- package and keeps no ledger of its own.
--
-- What an export needs, and what this adds:
--
--   ledger_accounts      the venue's own account codes. They are the venue's
--                        to choose; PLAN.md gap 41 recommends USALI so an
--                        export needs no translation, but nothing here
--                        imposes it.
--
--   account_mappings     which account a line lands in:
--                          PRODUCT_CATEGORY  keyed by products.category
--                          DEFAULT_EXPENSE   the fallback for any other line
--                          TAX               keyed by the tax percent, '11'
--                          PAYABLE           the creditor control account
--
--   invoice_posting_lines(invoice)
--                        each line with its expense and tax accounts and, if
--                        it cannot post, a `problem` that says why in words.
--                        An export refuses any invoice with a problem.
--
--   accounting_exports / accounting_export_items
--                        a batch of approved invoices, each tracked to POSTED
--                        or FAILED. An invoice can be in one live export only
--                        (a partial unique index): exporting it twice is
--                        refused by the database, and an item that FAILED can
--                        be exported again, so a retry repeats only what
--                        failed. This is FIN-FUNC-004's "versioned,
--                        idempotent exports; track posting status".
--
--   accounting_export_journal(export)
--                        the double entry the batch stands for: a debit per
--                        line, a debit per tax rate, a credit to payables.
--                        What the CSV download and the preview both read.
--
-- No provider is called from here. A provider adapter (P1.5) will read the
-- journal and report back through record_export_result; until one is chosen
-- the venue downloads the CSV, imports it, and marks the batch posted.
--
-- Gates: everything here is PURCHASING, read and write, like the accounting
-- periods (0098) it sits beside.
-- ---------------------------------------------------------------------------

create table public.ledger_accounts (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.organizations(id) on delete cascade,
  code text not null check (code ~ '^[A-Za-z0-9][A-Za-z0-9.\-]{0,19}$'),
  name text not null check (length(btrim(name)) between 1 and 120),
  active boolean not null default true,
  created_at timestamptz not null default now(),
  constraint ledger_accounts_code_once unique (org_id, code),
  constraint ledger_accounts_org_id unique (org_id, id)
);

create table public.account_mappings (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.organizations(id) on delete cascade,
  kind text not null check (kind in ('PRODUCT_CATEGORY', 'DEFAULT_EXPENSE', 'TAX', 'PAYABLE')),
  source_key text not null default '',
  account_id uuid not null,
  updated_at timestamptz not null default now(),
  constraint account_mappings_once unique (org_id, kind, source_key),
  -- The account must be this venue's: a composite key, not a trigger.
  constraint account_mappings_account foreign key (org_id, account_id)
    references public.ledger_accounts (org_id, id) on delete restrict,
  constraint account_mappings_key_shape check (
    (kind in ('DEFAULT_EXPENSE', 'PAYABLE') and source_key = '')
    or (kind = 'TAX' and source_key ~ '^[0-9]+(\.[0-9]+)?$')
    or (kind = 'PRODUCT_CATEGORY' and length(source_key) between 1 and 120))
);

create table public.accounting_exports (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.organizations(id) on delete cascade,
  provider text not null default 'CSV',
  note text,
  invoice_count integer not null default 0,
  total_amount numeric(18,5) not null default 0,
  created_at timestamptz not null default now(),
  created_by_email text default (auth.jwt() ->> 'email')
);

create table public.accounting_export_items (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.organizations(id) on delete cascade,
  export_id uuid not null references public.accounting_exports(id) on delete cascade,
  invoice_id uuid not null references public.supplier_invoices(id) on delete restrict,
  posting_status text not null default 'PENDING'
    check (posting_status in ('PENDING', 'POSTED', 'FAILED')),
  external_ref text,
  last_error text,
  updated_at timestamptz not null default now()
);

-- The idempotency: one live export per invoice. FAILED frees it for a retry.
create unique index accounting_export_items_live_once
  on public.accounting_export_items (org_id, invoice_id)
  where posting_status <> 'FAILED';

create index accounting_export_items_export on public.accounting_export_items (export_id);

do $$
declare t text;
begin
  foreach t in array array['ledger_accounts', 'account_mappings',
                           'accounting_exports', 'accounting_export_items'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format($p$create policy %I on public.%I for select to authenticated
                     using (public.can_read_section('PURCHASING', org_id))$p$, t || '_read', t);
    execute format($p$create policy %I on public.%I for insert to authenticated
                     with check (public.auth_can_write(org_id))$p$, t || '_insert', t);
    execute format($p$create policy %I on public.%I for update to authenticated
                     using (public.auth_can_write(org_id)) with check (public.auth_can_write(org_id))$p$,
                   t || '_update', t);
    execute format('revoke all on public.%I from anon', t);
    execute format('grant select, insert, update on public.%I to authenticated', t);
    execute format($g$create trigger %I before insert or update or delete on public.%I
                     for each row execute function public.require_section_write('PURCHASING')$g$,
                   t || '_section_guard', t);
    execute format('create trigger %I before insert on public.%I for each row execute function public.set_org_id()',
                   t || '_set_org', t);
    delete from public.section_read_rules where table_name = t;
    insert into public.section_read_rules (table_name, section_code) values (t, 'PURCHASING');
  end loop;
end $$;

-- Mappings may be removed (to re-point a category); accounts may not be
-- deleted while mapped, which the foreign key already refuses.
create policy account_mappings_delete on public.account_mappings for delete to authenticated
  using (public.auth_can_write(org_id));
grant delete on public.account_mappings to authenticated;


-- Each line of an invoice, with where it posts and why it cannot.
create or replace function public.invoice_posting_lines(p_invoice uuid)
returns table (
  line_id uuid,
  line_number integer,
  description text,
  category text,
  net numeric,
  tax_percent numeric,
  tax numeric,
  expense_account text,
  tax_account text,
  cost_centre text,
  problem text
)
language sql
stable
set search_path = ''
as $$
  with inv as (
    select i.id, i.org_id from public.supplier_invoices i where i.id = p_invoice
  ),
  map as (
    select m.kind, m.source_key, a.code
      from public.account_mappings m
      join public.ledger_accounts a on a.id = m.account_id and a.active
     where m.org_id = (select org_id from inv)
  )
  select
    l.id, l.line_number,
    coalesce(l.description, p.name),
    p.category,
    l.line_total,
    l.tax_percent,
    round(l.line_total * l.tax_percent / 100, 5),
    coalesce((select code from map where kind = 'PRODUCT_CATEGORY' and source_key = p.category),
             (select code from map where kind = 'DEFAULT_EXPENSE')),
    case when l.tax_percent = 0 then null
         else (select code from map where kind = 'TAX'
                and source_key::numeric = l.tax_percent) end,
    cc.code,
    case
      when coalesce((select code from map where kind = 'PRODUCT_CATEGORY' and source_key = p.category),
                    (select code from map where kind = 'DEFAULT_EXPENSE')) is null
        then 'no account for ' || coalesce('category "' || p.category || '"', 'a line without a product')
             || ', and no default expense account'
      when l.tax_percent <> 0
           and not exists (select 1 from map where kind = 'TAX' and source_key::numeric = l.tax_percent)
        then 'no account for tax at ' || trim(trailing '.' from trim(trailing '0' from l.tax_percent::text)) || '%'
      when not exists (select 1 from map where kind = 'PAYABLE')
        then 'no payables account'
    end
  from inv
  join public.supplier_invoice_lines l on l.invoice_id = inv.id
  left join public.products p on p.id = l.product_id
  left join public.purchase_order_lines pol on pol.id = l.purchase_order_line_id
  left join public.purchase_orders po on po.id = pol.purchase_order_id
  left join public.cost_centres cc on cc.id = po.cost_centre_id
  order by l.line_number, l.id;
$$;

comment on function public.invoice_posting_lines(uuid) is
  'Each line of a supplier invoice with its expense and tax account, cost '
  'centre, and a problem in words when it cannot post. Invoker rights.';

revoke all on function public.invoice_posting_lines(uuid) from anon;
grant execute on function public.invoice_posting_lines(uuid) to authenticated;


-- Make a batch. Every refusal names the invoice and the reason.
create or replace function public.create_accounting_export(p_invoices uuid[], p_note text default null)
returns uuid
language plpgsql
volatile
set search_path = ''
as $$
declare
  org uuid := public.auth_default_org_id();
  inv record;
  why text;
  new_id uuid;
begin
  if p_invoices is null or cardinality(p_invoices) = 0 then
    raise exception 'an export needs at least one invoice';
  end if;

  for inv in
    select i.id, i.invoice_number, i.status, i.org_id
      from unnest(p_invoices) as u(id)
      left join public.supplier_invoices i on i.id = u.id
  loop
    if inv.invoice_number is null or inv.org_id <> org then
      raise exception 'an invoice in this export is not one this venue can see';
    end if;
    if inv.status <> 'APPROVED_FOR_PAYMENT' then
      raise exception 'invoice % is %, not approved for payment', inv.invoice_number, inv.status;
    end if;
    if exists (select 1 from public.accounting_export_items x
                where x.invoice_id = inv.id and x.posting_status <> 'FAILED') then
      raise exception 'invoice % is already in an export', inv.invoice_number
        using hint = 'Only an export that failed can be sent again.';
    end if;
    if not exists (select 1 from public.supplier_invoice_lines l where l.invoice_id = inv.id) then
      raise exception 'invoice % has no lines to post', inv.invoice_number;
    end if;
    select string_agg(distinct p.problem, '; ') into why
      from public.invoice_posting_lines(inv.id) p where p.problem is not null;
    if why is not null then
      raise exception 'invoice % cannot post: %', inv.invoice_number, why;
    end if;
  end loop;

  insert into public.accounting_exports (org_id, note, invoice_count, total_amount)
  select org, nullif(btrim(p_note), ''), count(*), coalesce(sum(i.total_amount), 0)
    from public.supplier_invoices i where i.id = any (p_invoices)
  returning id into new_id;

  insert into public.accounting_export_items (org_id, export_id, invoice_id)
  select org, new_id, i.id from public.supplier_invoices i where i.id = any (p_invoices);

  return new_id;
end $$;

revoke all on function public.create_accounting_export(uuid[], text) from anon;
grant execute on function public.create_accounting_export(uuid[], text) to authenticated;


-- What came back: from a provider adapter, or the person who imported the CSV.
create or replace function public.record_export_result(
  p_export uuid, p_status text, p_error text default null, p_invoice uuid default null)
returns integer
language plpgsql
volatile
set search_path = ''
as $$
declare n integer;
begin
  if p_status not in ('POSTED', 'FAILED') then
    raise exception 'a result is POSTED or FAILED';
  end if;
  if p_status = 'FAILED' and nullif(btrim(p_error), '') is null then
    raise exception 'a failure needs the reason it failed';
  end if;
  update public.accounting_export_items x
     set posting_status = p_status,
         last_error = case when p_status = 'FAILED' then p_error end,
         updated_at = now()
   where x.export_id = p_export
     and (p_invoice is null or x.invoice_id = p_invoice)
     and x.posting_status = 'PENDING';
  get diagnostics n = row_count;
  return n;
end $$;

revoke all on function public.record_export_result(uuid, text, text, uuid) from anon;
grant execute on function public.record_export_result(uuid, text, text, uuid) to authenticated;


-- The double entry a batch stands for.
create or replace function public.accounting_export_journal(p_export uuid)
returns table (
  invoice_number text,
  invoice_date date,
  supplier text,
  account text,
  cost_centre text,
  description text,
  debit numeric,
  credit numeric
)
language sql
stable
set search_path = ''
as $$
  with items as (
    select i.id, i.invoice_number, i.invoice_date, s.name as supplier, i.total_amount, i.org_id
      from public.accounting_export_items x
      join public.supplier_invoices i on i.id = x.invoice_id
      left join public.suppliers s on s.id = i.supplier_id
     where x.export_id = p_export
  ),
  lines as (
    select it.*, pl.* from items it cross join lateral public.invoice_posting_lines(it.id) pl
  )
  select * from (
    select invoice_number, invoice_date, supplier, expense_account, cost_centre,
           description, net, 0::numeric
      from lines
    union all
    select invoice_number, invoice_date, supplier, tax_account, null,
           'Tax ' || trim(trailing '.' from trim(trailing '0' from tax_percent::text)) || '%',
           sum(tax), 0
      from lines where tax_percent <> 0
     group by invoice_number, invoice_date, supplier, tax_account, tax_percent
    union all
    select it.invoice_number, it.invoice_date, it.supplier,
           (select a.code from public.account_mappings m
              join public.ledger_accounts a on a.id = m.account_id
             where m.org_id = it.org_id and m.kind = 'PAYABLE'),
           null, 'Payable', 0, it.total_amount
      from items it
  ) j
  order by 1, 8, 4;
$$;

revoke all on function public.accounting_export_journal(uuid) from anon;
grant execute on function public.accounting_export_journal(uuid) to authenticated;


-- What is waiting to go: approved, not in a live export, and why not yet.
create or replace function public.invoices_to_export()
returns table (
  invoice_id uuid,
  invoice_number text,
  supplier text,
  invoice_date date,
  total_amount numeric,
  problems text
)
language sql
stable
set search_path = ''
as $$
  select i.id, i.invoice_number, s.name, i.invoice_date, i.total_amount,
         case
           when not exists (select 1 from public.supplier_invoice_lines l where l.invoice_id = i.id)
             then 'no lines to post'
           else (select string_agg(distinct p.problem, '; ')
                   from public.invoice_posting_lines(i.id) p where p.problem is not null)
         end
    from public.supplier_invoices i
    left join public.suppliers s on s.id = i.supplier_id
   where i.org_id = public.auth_default_org_id()
     and i.status = 'APPROVED_FOR_PAYMENT'
     and not exists (select 1 from public.accounting_export_items x
                      where x.invoice_id = i.id and x.posting_status <> 'FAILED')
   order by i.invoice_date, i.invoice_number;
$$;

revoke all on function public.invoices_to_export() from anon;
grant execute on function public.invoices_to_export() to authenticated;
