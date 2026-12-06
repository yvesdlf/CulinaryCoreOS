// ---------------------------------------------------------------------------
// Demo venue banner (0153)
// ---------------------------------------------------------------------------
// The mock-data banner covers a browser with no database. This covers a
// database whose venue is a demo: the screens work, the saves are real, and
// every figure was invented by a seed. Not dismissible, for the same reason.
// ---------------------------------------------------------------------------

import { useEffect, useState } from "react";
import { FlaskConical } from "lucide-react";
import { fetchIsDemoVenue } from "@/data/sample-data";

export function DemoVenueBanner() {
  const [isDemo, setIsDemo] = useState(false);
  useEffect(() => {
    let live = true;
    fetchIsDemoVenue().then((d) => { if (live) setIsDemo(d); }).catch(() => {});
    return () => { live = false; };
  }, []);
  if (!isDemo) return null;

  return (
    // No live-region role: it is there from the first paint and never
    // changes, and pages announce their own saves through role="status".
    <div
      className="flex items-center gap-2 border-b border-status-info bg-status-info-soft px-6 py-1.5 text-sm"
    >
      <FlaskConical className="size-4 shrink-0" aria-hidden="true" />
      <span>
        <strong className="font-medium">Demo venue.</strong>{" "}
        Every figure here is invented by the seed, not taken from a real kitchen.
      </span>
    </div>
  );
}
