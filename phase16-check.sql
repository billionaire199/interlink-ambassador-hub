-- Read-only diagnostics, after phase16.sql. PASS does not replace role testing.
with expected(name) as (values ('admins'),('progress'),('tasks'),('submissions'),('hub_profiles'),('hub_referrals'),('hub_settings'),('hub_announcements'),('hub_reviews'),('hub_deletion_requests'),('hub_growth_daily'),('hub_mentor_requests'),('hub_events'),('hub_portfolio'),('hub_readiness'),('hub_content_plans'),('hub_feedback'),('hub_audit'),('hub_launch_controls')),
gated(name) as (values ('progress'),('tasks'),('submissions'),('hub_profiles'),('hub_settings'),('hub_announcements'),('hub_events'),('hub_mentor_requests'),('hub_portfolio'),('hub_readiness'),('hub_content_plans'),('hub_feedback')),
checks as (
 select 'RLS: '||e.name as check_name,coalesce(c.relrowsecurity,false) as passed from expected e left join pg_namespace n on n.nspname='public' left join pg_class c on c.relnamespace=n.oid and c.relname=e.name and c.relkind='r'
 union all select 'No anonymous read: '||name,not coalesce(has_any_column_privilege('anon',to_regclass('public.'||name),'SELECT'),true) from expected where name<>'hub_launch_controls'
 union all select 'Maintenance policies: '||name,(select count(*)=3 from pg_policies p where p.schemaname='public' and p.tablename=gated.name and p.policyname in ('hub_maintenance_insert','hub_maintenance_update','hub_maintenance_delete') and p.permissive='RESTRICTIVE') from gated
 union all select 'Auth hook executable by Auth role',has_function_privilege('supabase_auth_admin','public.hub_before_user_created(jsonb)','EXECUTE')
 union all select 'Auth hook inaccessible to members',not has_function_privilege('authenticated','public.hub_before_user_created(jsonb)','EXECUTE')
 union all select 'Auth hook inaccessible to anonymous',not has_function_privilege('anon','public.hub_before_user_created(jsonb)','EXECUTE')
 union all select 'No client submission timestamp insert',not has_column_privilege('authenticated','public.submissions','created_at','INSERT')
 union all select 'No client submission owner insert',not has_column_privilege('authenticated','public.submissions','user_id','INSERT')
 union all select 'Audit not client writable',not has_table_privilege('authenticated','public.hub_audit','INSERT,UPDATE,DELETE')
 union all select 'Admin accounts exist',exists(select 1 from public.admins)
 union all select 'Registration is closed for testing',exists(select 1 from public.hub_launch_controls where id=1 and registration_mode='closed')
) select check_name,case when passed then 'PASS' else 'CHECK' end as result from checks order by check_name;
-- Hook activation is a Supabase Auth dashboard setting and must be tested separately.
