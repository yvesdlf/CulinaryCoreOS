# Workforce: what DOC1 asks against what exists (P5.1)

Requirements from DOC1 Appendix H.1. Checked against `main` on 2026-12-06.

| ID | Requirement | Before | After 0148 |
|---|---|---|---|
| WFM-FUNC-001 | Profile, status, skills and certifications, home location, station eligibility, availability | Employees with status and department (0023). Certifications gate rostering to a station (0026). Availability (0101) | Availability is now read in the venue's own hours (it was compared in UTC) |
| WFM-FUNC-002 | Demand-aware schedules; warn on availability, overtime, rest and labour-rule conflicts | Rota warnings for overlap, daily rest (11h), weekly rest (24h), 48-hour week and missing break (`engine/scheduling.ts`). A clash with availability is noted on the shift | **Overtime against the contract** is flagged, with the hours. Availability is correct for non-UTC venues |
| WFM-FUNC-003 | Shift swap, open shift, leave, approval, manager notification | Swaps with approval (0101). Leave with approval and notifications (0027, 0112). Open shifts could exist but nobody could take one | **Open shifts:** staff see the published ones still to come in the portal and take one (`claim_open_shift`), under the same rules as any assignment, and the managers are told. **Swaps notify:** accepted, a manager is asked; decided, the staff are told |
| WFM-FUNC-004 | Time-clock and payroll providers; minimum data | Clock-in and out, corrections, payroll runs that cannot pay twice (0026, 0064, 0114, 0137) | No change. A provider adapter waits on the owner's choice (with P5.3) |
| WFM-FUNC-005 | Station task lists, SOP acknowledgement, training records, certification expiry alerts | Training, exams and certificates (0034, 0035, 0044). Expiry alerts. HACCP checklists by section (0035, 0039, 0102). Documents acknowledged in the portal (0041) | No change |

Tests: `supabase/tests/87_the_rota_in_the_venues_hours.sql` and
`engine/scheduling.test.ts` ("overtime against the contract").

## Still open, and why

- **Demand-aware scheduling** (part of WFM-FUNC-002, Should Have). Cover
  forecasts exist (0107), but the rota does not use them. Turning covers into
  hours needs the venue's own standard, such as covers per labour hour by
  department. That number is the owner's to set, not one to invent. Once it
  is set, the rota can show forecast covers and target hours per day beside
  the hours rostered.
- **Time-clock and payroll provider** (WFM-FUNC-004): waits on the provider.
