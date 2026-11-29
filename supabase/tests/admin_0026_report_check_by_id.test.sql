-- admin/0026 · Anyone holding a report's QR link can look it up by id, and learns nothing else.

create temporary table fx26 (
    super_admin uuid, lab uuid, medtech uuid, patient uuid, session uuid,
    session_report uuid, patient_report uuid
) on commit drop;
grant select on fx26 to anon, authenticated;

do $$
declare
    f fx26;
begin
    f.super_admin := tests.create_user('s26@example.test', 'admin');
    f.medtech     := tests.create_user('tech26@example.test');

    perform tests.act_as(f.super_admin);
    f.lab := public.console_create_organization('Report Check Lab');

    perform tests.act_as_owner();
    insert into public.organization_members (user_id, organization_id, role)
    values (f.medtech, f.lab, 'medtech');

    -- Registered through the app's path, so admin/0002's trigger files the patient.
    perform tests.act_as(f.medtech);
    insert into public.patients (lastname, firstname, sex, birthdate, psgc_barangay_code, created_by)
    values ('Check', 'Alpha', 'F', '2012-01-01', '0722217001', f.medtech);

    perform tests.act_as_owner();
    select id into f.patient from public.patients where lastname = 'Check' and firstname = 'Alpha';
    insert into public.sessions (user_id, patient_id, device_id) values (f.medtech, f.patient, 'd')
        returning id into f.session;

    insert into public.reports (report_type, session_id, user_id, generated_at, total_samples,
                                total_eggs_confirmed, positive_species, lpf_per_species)
    values ('session', f.session, f.medtech, '2026-11-22 14:05:05.678+00', 10, 7,
            array['Ascaris lumbricoides'],
            '{"Ascaris lumbricoides": {"min": 0, "max": 4}}'::jsonb)
    returning id into f.session_report;
    insert into public.reports (report_type, patient_id, session_ids, user_id, generated_at,
                                total_samples, total_eggs_confirmed)
    values ('patient', f.patient, array[f.session], f.medtech, '2026-11-22 14:05:05.678+00', 10, 0)
    returning id into f.patient_report;

    insert into fx26 select f.*;
end;
$$;

-- A signed-out visitor: the doctor holding the paper.
select set_config('request.jwt.claims', json_build_object('role', 'anon')::text, true);
set local role anon;

do $$
declare
    f fx26;
    r record;
begin
    select * into f from fx26;

    select * into r from public.console_check_report_by_id(f.session_report);
    perform tests.check(r.report_type = 'session', 'a session report is found by its id alone');
    perform tests.check(r.generated_at = '2026-11-22 14:05:05.678+00'::timestamptz,
        'it says when the report was made');
    perform tests.check(r.laboratory_name = 'Report Check Lab', 'it names the patient''s laboratory');
    perform tests.check(r.total_samples = 10 and r.total_eggs_confirmed = 7, 'it returns the totals');
    perform tests.check(r.positive_species = array['Ascaris lumbricoides'], 'it returns the positive species');
    perform tests.check((r.lpf_per_species -> 'Ascaris lumbricoides' ->> 'max')::int = 4,
        'it returns the stored LPF ranges');

    select * into r from public.console_check_report_by_id(f.patient_report);
    perform tests.check(r.report_type = 'patient' and r.laboratory_name = 'Report Check Lab'
        and r.total_samples = 10, 'a patient report is found by its id alone');

    perform tests.check(
        (select count(*) from public.console_check_report_by_id(f.session_report)) = 1,
        'one report id answers with exactly one row');
    perform tests.check(
        not exists (select 1 from public.console_check_report_by_id(gen_random_uuid())),
        'an unknown id returns no row');

    -- The function is the only door: the table itself stays closed to a signed-out visitor.
    begin
        perform tests.check(not exists (select 1 from public.reports),
            'a signed-out visitor reads no report row directly');
    exception when insufficient_privilege then
        null;
    end;
end;
$$;

reset role;
select set_config('request.jwt.claims', '', true);

do $$
declare
    cols text[];
begin
    select array_agg(a.attname::text order by a.attnum) into cols
      from pg_catalog.pg_proc p
      cross join lateral unnest(p.proargnames, p.proargmodes) with ordinality as a(attname, mode, attnum)
     where p.proname = 'console_check_report_by_id' and a.mode = 't';
    perform tests.check(
        cols = array['report_type', 'generated_at', 'laboratory_name', 'total_samples',
                     'total_eggs_confirmed', 'positive_species', 'lpf_per_species'],
        'the check returns no identity: no patient, session, user or medtech column');
end;
$$;

-- admin/0025's lookup is gone, and only the two Data API roles may call the new one.
do $$
begin
    perform tests.check(
        not exists (select 1 from pg_catalog.pg_proc where proname = 'console_check_report'),
        '0025''s four-part lookup is dropped');
    perform tests.check(
        not pg_catalog.has_function_privilege('public', 'public.console_check_report_by_id(uuid)', 'execute')
        and pg_catalog.has_function_privilege('anon', 'public.console_check_report_by_id(uuid)', 'execute')
        and pg_catalog.has_function_privilege('authenticated', 'public.console_check_report_by_id(uuid)', 'execute'),
        'anon and authenticated may call the lookup; public may not');
end;
$$;
