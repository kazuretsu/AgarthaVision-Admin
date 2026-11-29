-- admin/0026 · Check a report from its QR code by the report id alone (14zcqnty9bj)
--
-- Run via: Supabase dashboard → SQL Editor → paste → Run. By hand, once.
-- Requires: admin/0025 (report check).
--
-- The app's QR code now links to `/verify/report?id=<report>` (mobile 86d4a6jzt): the report
-- id alone, so the code stays small enough to scan from a screen. admin/0025's function also
-- wanted the session or patient id and the second the report was made, which the stored row
-- already holds, so every id-only link would read as unknown. This replaces it with a lookup
-- by id. The id is a random UUID, failed lookups still count toward the console's attempt
-- limits, and the reader proves the paper by comparing its findings with these.
--
-- The console code that calls 0025's function stops working once this runs: apply it with
-- the console change that calls the function below.

begin;

drop function public.console_check_report(uuid, uuid, uuid, bigint);

-- No row: no report has this id (or it has not synced yet). One row: when it was made,
-- which laboratory, its type and its stored findings. Never a patient's or medtech's
-- identity, and never a record id.
create function public.console_check_report_by_id(p_report_id uuid)
returns table (
    report_type           text,
    generated_at          timestamptz,
    laboratory_name       text,
    total_samples         integer,
    total_eggs_confirmed  integer,
    positive_species      text[],
    lpf_per_species       jsonb
)
language sql
stable
security definer
set search_path = ''
as $$
    select rep.report_type,
           rep.generated_at,
           o.name,
           rep.total_samples,
           rep.total_eggs_confirmed,
           rep.positive_species,
           rep.lpf_per_species
      from public.reports rep
      left join public.sessions s on s.id = rep.session_id
      left join public.patient_organizations po
             on po.patient_id = coalesce(rep.patient_id, s.patient_id)
      left join public.organizations o on o.id = po.organization_id
     where rep.id = p_report_id;
$$;

revoke execute on function public.console_check_report_by_id(uuid) from public;
grant execute on function public.console_check_report_by_id(uuid) to anon, authenticated;

commit;
