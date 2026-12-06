import { describe, expect, it, vi } from "vitest";
import { createElement } from "react";
import { renderToStaticMarkup } from "react-dom/server";
import { ErrorBoundary } from "./error-boundary";

describe("ErrorBoundary", () => {
  it("turns a thrown error into state, scrubbed", () => {
    expect(ErrorBoundary.getDerivedStateFromError(new Error("bad"))).toEqual({ message: "bad" });
    expect(ErrorBoundary.getDerivedStateFromError(new Error("no row for owner@x.test")))
      .toEqual({ message: "no row for [email]" });
  });

  it("clears a caught error when the route changes, and only then", () => {
    const b = new ErrorBoundary({ children: null, where: "page", resetKey: "/a" });
    const calls: unknown[] = [];
    b.setState = ((s: unknown) => { calls.push(s); }) as never;
    b.state = { message: "boom" };
    b.componentDidUpdate({ children: null, where: "page", resetKey: "/a" });
    expect(calls).toEqual([]);
    (b as unknown as { props: unknown }).props = { children: null, where: "page", resetKey: "/b" };
    b.componentDidUpdate({ children: null, where: "page", resetKey: "/a" });
    expect(calls).toEqual([{ message: null }]);
  });

  it("renders the children until something throws, then the way out", () => {
    const child = createElement("p", null, "the page");
    const b = new ErrorBoundary({ children: child, where: "page" });
    expect(renderToStaticMarkup(b.render() as never)).toBe("<p>the page</p>");

    b.state = { message: "Cannot read properties of undefined" };
    const html = renderToStaticMarkup(b.render() as never);
    expect(html).toContain('role="alert"');
    expect(html).toContain("Something went wrong on this screen.");
    expect(html).toContain("Reload");
    expect(html).toContain("Cannot read properties of undefined");
    expect(html).not.toContain("the page");
  });

  it("reports what it caught", () => {
    const spy = vi.spyOn(console, "error").mockImplementation(() => {});
    const b = new ErrorBoundary({ children: null, where: "page" });
    b.componentDidCatch(new Error("kaput"), { componentStack: "\n    at Reports\n    at Shell" });
    expect(spy).toHaveBeenCalledWith("[ccos] page at Reports: kaput");
  });
});
