/**
 * Checking a report from the QR code printed on it (14zcqnty9bj). The app links each session
 * and patient PDF to `/verify/report?id=<report>` (mobile 86d4a6jzt): the report id alone, so
 * the code stays small enough to scan from a screen. Pure rules: which links are well formed,
 * and what the page shows for each answer. The database (admin/0026) finds the report.
 */
import type { AttemptKeys } from "./attempt-limits";
import { formatLpfRange, lpfDescriptor, type LpfDensity } from "./clinical";
import { isUuid } from "./ids";

/** A well-formed link: one report id, lower-cased. */
export interface ReportCheckLink {
  reportId: string;
}

/** What a confirmed link shows: never a patient's or medtech's identity (constraint #14). */
export interface CheckedReport {
  reportType: "session" | "patient";
  generatedAt: string;
  laboratoryName: string | null;
  totalSamples: number;
  totalEggsConfirmed: number;
  positiveSpecies: string[];
  lpfPerSpecies: Record<string, Pick<LpfDensity, "min" | "max">>;
}

/** The database's answer, plus the two the page adds itself. */
export type ReportCheckOutcome =
  { kind: "confirmed"; report: CheckedReport } | { kind: "not_found" };

type SearchParams = Record<string, string | string[] | undefined>;

/** One value per name; a repeated parameter is a malformed link, not a choice. */
function single(params: SearchParams, name: string): string | null {
  const value = params[name];
  return typeof value === "string" ? value : null;
}

/**
 * The link's report id, or null when it is missing, repeated or not a UUID. A malformed link
 * is answered like an unknown report. Any other parameter is ignored: links from earlier test
 * builds also carried `session` or `patient` and `ts`, and the stored row already holds both.
 */
export function parseReportCheckLink(params: SearchParams): ReportCheckLink | null {
  const reportId = single(params, "id");
  if (!isUuid(reportId)) return null;
  return { reportId: reportId.toLowerCase() };
}

/** One species line on the page, in the app's `0–4 LPF` wording. */
export interface CheckedSpeciesRow {
  species: string;
  range: string;
}

/**
 * The species to list: every positive species, then any other species with a stored range
 * above zero, alphabetically, each with its range. Empty for a report with no parasites.
 */
export function checkedSpeciesRows(report: CheckedReport): CheckedSpeciesRow[] {
  const names = new Set(report.positiveSpecies);
  for (const [species, density] of Object.entries(report.lpfPerSpecies)) {
    if (lpfDescriptor(density.max) !== null) names.add(species);
  }
  return [...names]
    .sort((a, b) => a.localeCompare(b))
    .map((species) => {
      const density = report.lpfPerSpecies[species];
      return { species, range: density ? formatLpfRange(density) : "Range not recorded" };
    });
}

/** The report type as the page names it. */
export function reportTypeLabel(type: CheckedReport["reportType"]): string {
  return type === "session" ? "Session report (one smear)" : "Patient report (several sessions)";
}

/**
 * What a failed check is counted under. A report check has no email, so the visitor's IP
 * takes the email's place: five failed checks from one address within the window refuse the
 * next (`ATTEMPT_LIMITS.email`). The IP column stays empty, so failed checks never use up
 * the sign-in forms' shared per-IP allowance.
 */
export function reportCheckAttemptKeys(ip: string | null): AttemptKeys {
  return {
    kind: "report_check",
    email: `report-check:${ip ?? "unknown"}`,
    ip: null,
    invitationToken: null,
  };
}
