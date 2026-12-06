// ---------------------------------------------------------------------------
// Reading a takings file into rows for import_takings
// ---------------------------------------------------------------------------
// The columns are the ones docs/POS_IMPORT_CONTRACT.md names. This only finds
// them and lifts each row out as text; whether a value is a date, a known
// outlet or a number is decided by the database, once, for every row, so the
// rules live in one place and a till that sends a file directly gets the same
// answer as a person who uploads one.
// ---------------------------------------------------------------------------

import type { TakingsFileRow } from "@/data/purchasing";

/** Header names accepted for each field, compared lower-case and trimmed. */
const COLUMNS: Record<keyof TakingsFileRow, string[]> = {
  date: ["date", "business date", "business_date"],
  outlet: ["outlet", "outlet code", "outlet_code", "department"],
  channel: ["channel", "channel code", "channel_code"],
  gross: ["gross", "gross sales", "gross_sales"],
  covers: ["covers", "guests"],
  commission: ["commission", "platform commission"],
};

const REQUIRED: (keyof TakingsFileRow)[] = ["date", "outlet", "channel", "gross"];

export interface TakingsFile {
  rows: TakingsFileRow[];
  /** Why the file cannot be read at all: a missing column, or no rows. */
  problems: string[];
}

export function readTakingsFile(table: string[][]): TakingsFile {
  const [header, ...body] = table;
  if (!header) return { rows: [], problems: ["the file is empty"] };

  const names = header.map((h) => h.trim().toLowerCase());
  const at = {} as Record<keyof TakingsFileRow, number>;
  for (const field of Object.keys(COLUMNS) as (keyof TakingsFileRow)[]) {
    at[field] = names.findIndex((n) => COLUMNS[field].includes(n));
  }
  const missing = REQUIRED.filter((f) => at[f] < 0);
  if (missing.length > 0) {
    return {
      rows: [],
      problems: missing.map((f) => `the file has no "${f}" column`),
    };
  }

  const rows: TakingsFileRow[] = [];
  for (const cells of body) {
    // A blank line, or one with nothing but separators, is not a row.
    if (cells.every((c) => c.trim() === "")) continue;
    const get = (f: keyof TakingsFileRow) => (at[f] < 0 ? "" : (cells[at[f]] ?? "").trim());
    const row: TakingsFileRow = {
      date: get("date"),
      outlet: get("outlet"),
      channel: get("channel"),
      gross: get("gross"),
    };
    // A blank optional field is left out, not sent as "", so it reads as
    // "not given" rather than as a value that is not a number.
    if (get("covers") !== "") row.covers = get("covers");
    if (get("commission") !== "") row.commission = get("commission");
    rows.push(row);
  }
  if (rows.length === 0) return { rows, problems: ["the file has a header and no rows"] };
  return { rows, problems: [] };
}
