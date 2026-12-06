// ---------------------------------------------------------------------------
// Integrations (0154)
// ---------------------------------------------------------------------------
// Every integration on one screen: whether it is set up, when it last did
// something, and what is failing. "Not configured" is a state, not an error.
// No key or channel config is ever shown; the database does not return them.
// ---------------------------------------------------------------------------

import { useEffect, useState } from "react";

import {
  Table, TableBody, TableCell, TableHead, TableHeader, TableRow,
} from "@/components/ui/table";
import {
  fetchIntegrationStatus, type IntegrationState, type IntegrationStatus,
} from "@/data/sample-data";

const STATE: Record<IntegrationState, { label: string; tone: string }> = {
  CONFIGURED: { label: "Working", tone: "text-status-success" },
  FAILING: { label: "Failing", tone: "text-status-danger font-medium" },
  NOT_CONFIGURED: { label: "Not configured", tone: "text-muted-foreground" },
  AWAITING_PROVIDER: { label: "Waiting on provider", tone: "text-muted-foreground" },
};

export function IntegrationsTab() {
  const [rows, setRows] = useState<IntegrationStatus[] | null>(null);
  const [error, setError] = useState<string | null>(null);

  useEffect(() => {
    let live = true;
    fetchIntegrationStatus()
      .then((r) => { if (live) setRows(r); })
      .catch((e) => { if (live) setError(e instanceof Error ? e.message : String(e)); });
    return () => { live = false; };
  }, []);

  if (error) return <p className="py-6 text-sm text-muted-foreground">{error}</p>;
  if (!rows) return <p className="py-12 text-center text-sm text-muted-foreground">Loading…</p>;

  return (
    <div className="overflow-x-auto rounded-lg border">
      <Table>
        <TableHeader>
          <TableRow>
            <TableHead>Integration</TableHead>
            <TableHead>Area</TableHead>
            <TableHead>State</TableHead>
            <TableHead>Last activity</TableHead>
            <TableHead>Errors</TableHead>
            <TableHead>Set up</TableHead>
          </TableRow>
        </TableHeader>
        <TableBody>
          {rows.map((r) => (
            <TableRow key={r.integration}>
              <TableCell className="font-medium">{r.integration}</TableCell>
              <TableCell>{r.area}</TableCell>
              <TableCell className={STATE[r.state]?.tone}>{STATE[r.state]?.label ?? r.state}</TableCell>
              <TableCell className="whitespace-nowrap">
                {r.lastActivity ? new Date(r.lastActivity).toLocaleString() : "Never"}
              </TableCell>
              <TableCell className="max-w-sm whitespace-normal break-words">
                {r.errors > 0 ? (
                  <span className="text-status-danger">
                    {r.errors}{r.lastError ? `: ${r.lastError}` : ""}
                  </span>
                ) : "None"}
              </TableCell>
              <TableCell className="text-muted-foreground">{r.detail}</TableCell>
            </TableRow>
          ))}
        </TableBody>
      </Table>
    </div>
  );
}
