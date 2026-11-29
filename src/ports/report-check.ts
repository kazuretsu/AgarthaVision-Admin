import type { ReportCheckLink, ReportCheckOutcome } from "@/domain/report-check";

/**
 * Looks up the report a QR link names (14zcqnty9bj). Answers for exactly that one report id
 * and returns no identity: the adapter goes through admin/0026's `console_check_report_by_id`,
 * never the service role.
 */
export interface ReportCheckPort {
  checkReport(link: ReportCheckLink): Promise<ReportCheckOutcome>;
}

/** The check could not be made (database unreachable, function missing): try again later. */
export class ReportCheckError extends Error {
  constructor(cause?: unknown) {
    super("The report could not be checked.", { cause });
    this.name = "ReportCheckError";
  }
}
