// ---------------------------------------------------------------------------
// A crash shows a way out, not a blank page — P0.4
// ---------------------------------------------------------------------------
// Two of these: one around the whole app, and one around each page inside the
// shell, reset by the route, so a page that throws leaves the sidebar working
// and moving to another page clears the error. The fallback says what
// happened in words, offers a reload and the dashboard, and shows the message
// (scrubbed — see lib/error-reporting) for whoever is asked to look.
// ---------------------------------------------------------------------------

import { Component, type ErrorInfo, type ReactNode } from "react";
import { reportError, scrub } from "@/lib/error-reporting";

interface Props {
  children: ReactNode;
  /** Where this boundary sits, for the report: "app" or "page". */
  where: string;
  /**
   * When this changes, a caught error is cleared (the page boundary passes
   * the route). The children are not remounted, so a page that did not
   * crash keeps its state across a change of path.
   */
  resetKey?: string;
}
interface State {
  message: string | null;
}

export class ErrorBoundary extends Component<Props, State> {
  state: State = { message: null };

  static getDerivedStateFromError(error: unknown): State {
    return { message: scrub(error instanceof Error ? error.message : String(error)) };
  }

  componentDidUpdate(prev: Props): void {
    if (this.state.message != null && prev.resetKey !== this.props.resetKey) {
      this.setState({ message: null });
    }
  }

  componentDidCatch(error: unknown, info: ErrorInfo): void {
    const first = (info.componentStack ?? "").trim().split("\n")[0] ?? "";
    reportError(error, `${this.props.where} ${first}`.trim());
  }

  render(): ReactNode {
    if (this.state.message == null) return this.props.children;
    return <CrashFallback message={this.state.message} />;
  }
}

export function CrashFallback({ message }: { message: string }) {
  return (
    <div role="alert" className="mx-auto max-w-xl space-y-3 p-8 text-sm">
      <h1 className="text-lg font-medium">Something went wrong on this screen.</h1>
      <p className="text-muted-foreground">
        Nothing you had already saved is lost. Reloading usually clears it; if it
        happens again, tell whoever looks after the system what you were doing.
      </p>
      <div className="flex gap-2">
        <button
          type="button" onClick={() => window.location.reload()}
          className="rounded-md border px-3 py-1.5 hover:bg-muted"
        >
          Reload
        </button>
        <a href="/" className="rounded-md px-3 py-1.5 underline-offset-4 hover:underline">
          Go to the dashboard
        </a>
      </div>
      <details className="text-xs text-muted-foreground">
        <summary className="cursor-pointer">What the screen said</summary>
        <p className="mt-1 font-mono break-words">{message}</p>
      </details>
    </div>
  );
}
