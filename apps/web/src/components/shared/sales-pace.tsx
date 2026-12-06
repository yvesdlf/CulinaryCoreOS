/**
 * Sales against the forecast — D2 of docs/SIMPHONY_DASHBOARD_PLAN.md.
 *
 * Fifteen days around today from `sales_pace` (0142): bars for what was
 * posted, a tick for what was forecast, today shaded. Two sentences above it
 * answer the questions a manager asks of it — are we ahead or behind over the
 * last week, and what is expected over the next — and each says when it rests
 * on less than it seems: days nobody posted are left out rather than counted
 * as nothing, a comparison over different outlets says so, and a forecast on
 * fewer than three samples is called thin.
 *
 * Money, so gated to money-readers like the P&L card above it.
 */
import { useEffect, useState } from "react";
import { TriangleAlert } from "lucide-react";
import { Link } from "react-router-dom";

import { fetchSalesPace, type PaceDay } from "@/data/forecast";
import { CurrencyDisplay } from "@/components/shared/currency-display";
import { useToday } from "@/lib/today";
import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";

const COL = 10; // SVG units per day
const H = 60;

const dayLabel = (iso: string) =>
  new Date(`${iso}T00:00:00`).toLocaleDateString(undefined, {
    weekday: "short", day: "numeric",
  });

export function SalesPace({ maySeeMoney }: { maySeeMoney: boolean }) {
  const today = useToday();
  const [days, setDays] = useState<PaceDay[] | null>(null);
  const [failed, setFailed] = useState(false);

  useEffect(() => {
    if (!maySeeMoney) return;
    let live = true;
    fetchSalesPace(today)
      .then((d) => { if (live) setDays(d); })
      .catch(() => { if (live) setFailed(true); });
    return () => { live = false; };
  }, [maySeeMoney, today]);

  if (!maySeeMoney) return null;

  if (failed) {
    return (
      <Card>
        <CardHeader><CardTitle className="text-sm">Sales against the forecast</CardTitle></CardHeader>
        <CardContent className="text-sm text-muted-foreground">
          The forecast could not be read just now.
        </CardContent>
      </Card>
    );
  }
  if (!days) return null;

  // The page's today, not the server's: both are the venue's day in use, and
  // keeping one source means the shading and the sums cannot disagree.
  const past = days.filter((d) => d.onDate < today && d.actualNet != null && d.forecastNet != null);
  const postedSum = past.reduce((s, d) => s + (d.actualNet ?? 0), 0);
  const forecastPastSum = past.reduce((s, d) => s + (d.forecastNet ?? 0), 0);
  const pace = forecastPastSum > 0 ? ((postedSum - forecastPastSum) / forecastPastSum) * 100 : null;
  const outletsDiffer = past.some((d) => d.outletsActual !== d.outletsForecast);

  const ahead = days.filter((d) => d.onDate > today && d.forecastNet != null);
  const aheadSum = ahead.reduce((s, d) => s + (d.forecastNet ?? 0), 0);
  const thin = days.some((d) => d.forecastNet != null && d.thinEvidence);

  const nothing = days.every((d) => d.actualNet == null && d.forecastNet == null);
  const max = Math.max(1, ...days.map((d) => Math.max(d.actualNet ?? 0, d.forecastNet ?? 0)));
  const y = (n: number) => H - (n / max) * (H - 4);

  return (
    <Card>
      <CardHeader className="pb-2">
        <CardTitle className="text-sm">
          {/* D4: the day-by-day detail behind the bars, over the same days. */}
          <Link
            to={`/reports?tab=posting&from=${days[0]?.onDate ?? today}&to=${days[days.length - 1]?.onDate ?? today}`}
            className="underline-offset-4 hover:underline"
          >
            Sales against the forecast
          </Link>
        </CardTitle>
      </CardHeader>
      <CardContent className="space-y-3 text-sm">
        {nothing ? (
          <p className="text-muted-foreground">
            Nothing posted or forecast in the week either side of today. Forecasts are made on the Sales page.
          </p>
        ) : (
          <>
            <div className="space-y-1">
              <p>
                {past.length === 0 ? (
                  <span className="text-muted-foreground">
                    No day in the last seven has both takings and a forecast to compare.
                  </span>
                ) : (
                  <>
                    Last {past.length === 1 ? "day" : `${past.length} days`} with both:{" "}
                    <CurrencyDisplay value={String(postedSum)} /> posted against{" "}
                    <CurrencyDisplay value={String(forecastPastSum)} /> forecast
                    {pace != null && (
                      <span className={pace >= 0 ? "text-primary" : "text-destructive"}>
                        {" "}— {Math.abs(pace).toFixed(1)}% {pace >= 0 ? "ahead" : "behind"}
                      </span>
                    )}
                    .
                  </>
                )}
              </p>
              <p>
                {ahead.length === 0 ? (
                  <span className="text-muted-foreground">No forecast made for the week ahead.</span>
                ) : (
                  <>
                    Next {ahead.length === 1 ? "day" : `${ahead.length} days`} forecast:{" "}
                    <CurrencyDisplay value={String(aheadSum)} />.
                  </>
                )}
              </p>
              {(outletsDiffer || thin) && (
                <p className="flex items-start gap-1 text-xs text-muted-foreground">
                  <TriangleAlert className="mt-0.5 h-3 w-3 shrink-0" aria-hidden />
                  <span>
                    {outletsDiffer && "On some days the takings and the forecast cover different outlets. "}
                    {thin && "Some forecasts rest on fewer than three past weeks."}
                  </span>
                </p>
              )}
            </div>

            <svg
              viewBox={`0 0 ${days.length * COL} ${H}`}
              preserveAspectRatio="none"
              className="h-24 w-full"
              role="img"
              aria-label="Takings posted (bars) and forecast (ticks), seven days either side of today"
            >
              {days.map((d, i) => {
                const x = i * COL;
                return (
                  <g key={d.onDate}>
                    {d.onDate === today && (
                      <rect x={x} y={0} width={COL} height={H} fill="var(--color-muted)" />
                    )}
                    {d.actualNet != null && (
                      <rect
                        x={x + 2} y={y(d.actualNet)} width={COL - 4} height={H - y(d.actualNet)}
                        fill="var(--color-primary)" opacity={0.8}
                      />
                    )}
                    {d.forecastNet != null && (
                      <line
                        x1={x + 1} x2={x + COL - 1} y1={y(d.forecastNet)} y2={y(d.forecastNet)}
                        stroke="var(--color-muted-foreground)" strokeWidth={2}
                        strokeDasharray={d.thinEvidence ? "2 1" : undefined}
                        vectorEffect="non-scaling-stroke"
                      />
                    )}
                  </g>
                );
              })}
            </svg>
            <div className="grid text-center text-[10px] text-muted-foreground"
                 style={{ gridTemplateColumns: `repeat(${days.length}, minmax(0, 1fr))` }}>
              {days.map((d) => (
                <span key={d.onDate} className={d.onDate === today ? "font-medium text-foreground" : undefined}>
                  {dayLabel(d.onDate).replace(/,/g, "")}
                </span>
              ))}
            </div>

            <details className="text-xs">
              <summary className="cursor-pointer text-muted-foreground">The figures</summary>
              <table className="mt-2 w-full tabular-nums">
                <thead>
                  <tr className="text-left text-muted-foreground">
                    <th className="font-normal">Day</th>
                    <th className="text-right font-normal">Posted</th>
                    <th className="text-right font-normal">Forecast</th>
                    <th className="text-right font-normal">Outlets</th>
                  </tr>
                </thead>
                <tbody>
                  {days.map((d) => (
                    <tr key={d.onDate}>
                      <td>{d.onDate}{d.onDate === today ? " (today)" : ""}</td>
                      <td className="text-right">
                        {d.actualNet == null ? "—" : <CurrencyDisplay value={String(d.actualNet)} />}
                      </td>
                      <td className="text-right">
                        {d.forecastNet == null ? "—" : <CurrencyDisplay value={String(d.forecastNet)} />}
                        {d.forecastNet != null && d.thinEvidence ? " (thin)" : ""}
                      </td>
                      <td className="text-right">{d.outletsActual} / {d.outletsForecast}</td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </details>
          </>
        )}
      </CardContent>
    </Card>
  );
}
