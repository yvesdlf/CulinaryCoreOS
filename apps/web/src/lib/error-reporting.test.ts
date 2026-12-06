import { describe, expect, it, vi } from "vitest";
import { recentCrashes, reportError, scrub } from "./error-reporting";

describe("scrub", () => {
  it("drops emails, tokens and long numbers, keeps the words", () => {
    expect(scrub("insert failed for chef@venue.test at 1.250.000 IDR"))
      .toBe("insert failed for [email] at [number] IDR");
    expect(scrub("auth eyJhbGciOiJIUzI1NiJ9.abc.def expired")).toBe("auth [token] expired");
    expect(scrub("row 42 missing")).toBe("row 42 missing");
  });
});

describe("reportError", () => {
  it("keeps the last five, newest first, scrubbed", () => {
    vi.spyOn(console, "error").mockImplementation(() => {});
    for (let i = 0; i < 7; i++) reportError(new Error(`boom ${i} owner@x.test`), "page");
    const r = recentCrashes();
    expect(r).toHaveLength(5);
    expect(r[0].message).toBe("boom 6 [email]");
    expect(r[4].message).toBe("boom 2 [email]");
  });
  it("accepts things that are not errors", () => {
    vi.spyOn(console, "error").mockImplementation(() => {});
    expect(reportError("plain string", "promise").message).toBe("plain string");
  });
});
