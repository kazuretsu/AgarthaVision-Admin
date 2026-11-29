-- admin/0025 · Failed report checks count toward the attempt limits under their own kind.
-- 0025's lookup function was replaced by admin/0026; its test is admin_0026_report_check_by_id.

-- Failed checks are recorded under their own kind.
insert into public.console_sign_in_attempts (kind, email_hash)
values ('report_check', repeat('a', 64));
