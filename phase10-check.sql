-- Phase 10 prelaunch diagnostics: read-only. Run in the Supabase SQL Editor.
-- PASS indicates a configuration check only, not a complete security audit.
with expected(name) as (
 values ('admins'),('progress'),('tasks'),('submissions'),('hub_profiles'),('hub_referrals'),('hub_settings'),('hub_announcements'),('hub_reviews')
), checks as (
 select 'RLS enabled: '||e.name as check_name, coalesce(c.relrowsecurity,false) as passed
 from expected e left join pg_namespace n on n.nspname='public'
 left join pg_class c on c.relnamespace=n.oid and c.relname=e.name and c.relkind='r'
 union all
 select 'Anonymous cannot read: '||name, not coalesce(has_table_privilege('anon',to_regclass('public.'||name),'SELECT'),true) from expected
 union all
 select 'Members cannot grant themselves admin', not has_table_privilege('authenticated','public.admins','INSERT,UPDATE,DELETE')
 union all
 select 'Members cannot modify referral table directly', not has_table_privilege('authenticated','public.hub_referrals','INSERT,UPDATE,DELETE')
 union all
 select 'Members cannot write reviews directly', not has_table_privilege('authenticated','public.hub_reviews','INSERT,UPDATE,DELETE')
 union all
 select 'Anonymous cannot execute admin metrics', not has_function_privilege('anon','public.hub_admin_metrics(timestamptz,timestamptz)','EXECUTE')
 union all
 select 'Anonymous cannot execute review function', not has_function_privilege('anon','public.hub_review_submission(bigint,text,text)','EXECUTE')
 union all
 select 'Anonymous cannot execute member leaderboard', not has_function_privilege('anon','public.hub_leaderboard()','EXECUTE')
 union all
 select 'At least one administrator configured', exists(select 1 from public.admins)
)
select check_name,case when passed then 'PASS' else 'CHECK' end as result from checks order by check_name;
