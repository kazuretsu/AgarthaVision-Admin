---
verified: 2026-11-29
commit: 5874858
---

# Report check: the QR code on a report (14zcqnty9bj)

Input: anyone holding a printed or PDF report who scans its QR code → Movement: the console
looks up that one report by its id → Output: a public page saying the report is in
AgarthaVision's records, with its stored findings to compare with the paper, or that no
report matches.

## Why

The app prints a QR code on every session and patient PDF (mobile ticket 86d4a6jzt). Reports
reach doctors through patients, not through the laboratory, so a reader needs a way to tell
whether the paper in front of them matches what the laboratory recorded. The code carries
only the report id, so it proves nothing by itself; the check is the reader comparing the
page's findings with the paper's.

## The link

`/verify/report?id=<report>` for session and patient reports alike: the id alone keeps the
code small enough to scan from a screen, and the stored row already holds the session or
patient and when it was made. Release builds of the app point at the production console,
which serves `main`; debug builds at the staging console.

## Steps

1. **The page.** `/verify/report` (`src/app/(public)/verify/report/page.tsx`) is outside the
   `(dashboard)` group, so the sign-in gate in that layout never runs for it, and it is the
   only page outside it besides the sign-in and invitation pages (constraint #3). A visitor
   whose console session just ended is not sent to `/login` (`signedOutPage`,
   `src/proxy.ts:36-44`). Every other unknown path still falls to `(dashboard)/[...missing]`
   and its gate.
2. **The link.** `parseReportCheckLink` (`src/domain/report-check.ts:44`) takes exactly one
   `id`, a uuid, and ignores any other parameter (earlier test builds also added `session` or
   `patient` and `ts`). A missing, repeated or malformed id is answered as an unknown report,
   and the database is not asked.
3. **The limit.** `checkReportLink` (`src/lib/report-check.ts:28`) runs the check inside
   `withAttemptLimit` under `reportCheckAttemptKeys` (`src/domain/report-check.ts:84`).
   A check has no email, so the visitor's IP takes the email's place: five failed checks
   (unknown reports) from one address within 15 minutes refuse the next
   before the database is asked. The IP column stays empty, so failed checks never use up the
   sign-in forms' per-IP allowance (`docs/map/processes/admin-gate.md`, Attempt limits).
4. **The lookup.** `ReportCheckPort.checkReport` (`src/ports/report-check.ts`), over the
   request's own client (`src/adapters/supabase/report-check.ts:24`): signed out, that is
   the anon key. It calls `console_check_report_by_id` (`admin/0026`), never the service role.
5. **The function.** `console_check_report_by_id`
   (`supabase/migrations/admin/0026_report_check_by_id.sql:23`) reads one `reports` row by
   id, as a security-definer function granted to `anon` and `authenticated`. It replaced
   admin/0025's `console_check_report`, which also wanted the session or patient id and `ts`
   and is dropped. No row: no report has that id, or it has not synced yet. A row carries the
   report type, `generated_at`, the patient's laboratory name (`patient_organizations`), the
   sample and egg totals, `positive_species` and `lpf_per_species`.
6. **What it shows.** `ReportCheckView` (`src/components/report-check/ReportCheckView.tsx`):
   the confirmation, laboratory, report type, generated time, fields examined, eggs confirmed
   and each species with its range (`checkedSpeciesRows`, `src/domain/report-check.ts:60`),
   or "No parasites found."; otherwise one notice for an unknown report (with the
   offline-sync note), the attempt limit, or a check that could not be made.

## Hits / Does not hit

- **Hits:** `public.reports` (read, one row), `public.sessions`, `public.patient_organizations`
  and `public.organizations` (joined for the laboratory name), `console_sign_in_attempts`
  (failed checks, kind `report_check`).
- **Does not hit:** any patient or profile column, the `reports` bucket, the PDF itself.

## Surfaces

The page names no patient (name, sex, birthdate, address, session label) and no medtech
(constraint #14), and returns no record id. Holding a report's id is
what lets someone see its findings, the same as holding the paper.

## Connected to

- `docs/map/processes/admin-gate.md` — the gate this page is outside, and the attempt limits.
- `docs/map/objects/ports.md` — `ReportCheckPort`.
- `docs/map/objects/provider-registry.md` — `getReportCheck()`.
