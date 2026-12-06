# POS import contract

What a till must hand CulinaryCoreOS, and what CulinaryCoreOS does with it.
Enforced by `import_takings` (migration 0146) and the items import on the Menu
engineering page. Tests: `supabase/tests/85_a_till_file_is_read_once.sql`,
`apps/web/src/lib/takings-file.test.ts`, the "takings file import" browser test.

**Scope today: files only.** A person uploads a till's export, or a scheduled
job hands the same file to `import_takings`. Both are recorded as source
`FILE`. No live POS adapter exists (P2.5 is waiting on the vendor), so nothing
here is real-time and nothing should be described as such.

## 1. Takings: per business date, outlet and channel

CSV, UTF-8, first line a header. Column order does not matter; names are
matched case-insensitively.

| Column | Required | Also accepted as | Value |
|---|---|---|---|
| `date` | yes | `business date` | The **business date**, `YYYY-MM-DD`. Not the timestamp of the sale: takings after midnight belong to the day the venue opened. Not after the venue's today. |
| `outlet` | yes | `outlet code`, `department` | The code of one of the venue's business units, exactly as set up. |
| `channel` | yes | `channel code` | The code of one of the venue's revenue channels. |
| `gross` | yes | `gross sales` | What the customer paid, tax included, as a plain decimal with a dot (`125000` or `125000.50`; no thousands separator, no currency sign). A refund is a negative line. |
| `covers` | no | `guests` | Whole number. Blank means "not counted", not zero. |
| `commission` | no | `platform commission` | What a platform kept, plain decimal, not negative. Blank means "nobody has said". |

Lines with the same date, outlet and channel are **summed**: a till may send
one line per sale, per shift or per day. Refunds are netted on the day they
were given, not moved back to the day of the original sale.

### What is refused, and how

Every line is checked before anything is written. If any line is wrong the
whole file is refused, nothing is written, and the refusal lists each problem
by row number (data rows, not counting the header or blank lines), for example:

    row 4: "2024-04-31" is not a date (YYYY-MM-DD)
    row 9: no outlet with code "BAR2"
    row 12: gross "1.250,00" is not a number

A file is also refused when, after summing:

- a day's refunds exceed its sales (it would be stored negative);
- a day's commission is more than its takings;
- a day it would write was **typed by hand** in the Takings tab. A file never
  overwrites a person's figure; the refusal names the day so a person decides.

Refused files are kept on record (`pos_import_batches`, status `REFUSED`).

### Idempotency and corrections

The key is a SHA-256 of the file's rows. The same rows offered again are
refused ("already imported on …") whatever the file is called, and nothing
changes. A **corrected** export (different rows) for days an earlier file
wrote replaces those days: the newer file wins.

At most 5,000 lines per file. Split a longer export.

### Where it lands

`daily_takings`, source `FILE`, and from there `revenue_daily` and every
revenue report. Who may import: anyone with write access to the Revenue
section. A signed-out caller cannot.

## 2. Items: per dish over a period

The existing import on Menu engineering: a CSV of item name, units sold and,
optionally, net sales, matched to recipes by name; unmatched lines are listed
and skipped. The period (name, first and last day) is confirmed by the person
importing.

The same file (byte for byte, by SHA-256 of its text) is refused the second
time ("This file was already imported. Nothing was changed."). To replace a
period, delete it and import the corrected file.

## 3. Not covered yet

- A live adapter that reads the till's API (P2.5, needs the vendor).
- Tenders, discounts, voids and tax split out of gross: the till keeps those;
  CulinaryCoreOS needs gross, covers and commission to cost a menu.
- Hourly takings. A business date is the finest grain stored.
