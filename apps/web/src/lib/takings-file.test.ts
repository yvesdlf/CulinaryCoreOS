import { describe, expect, it } from "vitest";
import { readTakingsFile } from "./takings-file";

describe("readTakingsFile", () => {
  it("finds the columns by name, in any order, and keeps values as text", () => {
    const f = readTakingsFile([
      ["Gross", "Channel", "Outlet", "Business date", "Covers"],
      ["100000", "DINE", "BAR", "2024-04-01", "10"],
      ["-20000", "DINE", "BAR", "2024-04-01", ""],
    ]);
    expect(f.problems).toEqual([]);
    expect(f.rows).toEqual([
      { date: "2024-04-01", outlet: "BAR", channel: "DINE", gross: "100000", covers: "10" },
      { date: "2024-04-01", outlet: "BAR", channel: "DINE", gross: "-20000" },
    ]);
  });

  it("names every required column that is missing", () => {
    expect(readTakingsFile([["date", "amount"], ["2024-04-01", "1"]]).problems).toEqual([
      'the file has no "outlet" column',
      'the file has no "channel" column',
      'the file has no "gross" column',
    ]);
  });

  it("skips blank lines and refuses a file with no rows", () => {
    const f = readTakingsFile([["date", "outlet", "channel", "gross"], ["", "", "", ""]]);
    expect(f.rows).toEqual([]);
    expect(f.problems).toEqual(["the file has a header and no rows"]);
    expect(readTakingsFile([]).problems).toEqual(["the file is empty"]);
  });

  it("does not judge a value: a bad number is passed on for the database to name", () => {
    const f = readTakingsFile([["date", "outlet", "channel", "gross"], ["31/04/2024", "X", "Y", "1o0"]]);
    expect(f.rows[0]).toEqual({ date: "31/04/2024", outlet: "X", channel: "Y", gross: "1o0" });
  });
});
