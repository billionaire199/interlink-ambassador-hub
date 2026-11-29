-- Read-only configuration checks (not a live role isolation test).
with expected(name) as (values ('hub_program_members'),('hub_team_leaders'),('hub_score_rules'),('hub_campaigns'),('hub_campaign_members'),('hub_event_attendance'),('hub_team_announcements')),
checks as (
select 'RLS: '||name as check_name,coalesce((select c.relrowsecurity from pg_catalog.pg_class c where c.oid=to_regclass('public.'||name)),false) as passed from expected
union all select 'Anonymous cannot read: '||name,not coalesce(has_any_column_privilege('anon',to_regclass('public.'||name),'SELECT'),true) from expected
union all select 'No direct client insert: '||name,not coalesce(has_any_column_privilege('authenticated',to_regclass('public.'||name),'INSERT'),true) from expected
union all select 'No direct client update: '||name,not coalesce(has_any_column_privilege('authenticated',to_regclass('public.'||name),'UPDATE'),true) from expected
union all select 'No direct client delete: '||name,not coalesce(has_table_privilege('authenticated',to_regclass('public.'||name),'DELETE'),true) from expected
union all select 'Internal score rows not exposed',not has_function_privilege('authenticated','public.hub_score_rows(date,date)','EXECUTE')
union all select 'Anonymous cannot manage roles',not has_function_privilege('anon','public.hub_program_manage(uuid,text,boolean)','EXECUTE')
union all select 'Anonymous cannot rank',not has_function_privilege('anon','public.hub_rank19(date,date)','EXECUTE')
union all select 'Anonymous cannot report',not has_function_privilege('anon','public.hub_report19(date,date)','EXECUTE')
union all select 'Public enrollment closed or test only',exists(select 1 from public.hub_launch_controls where id=1 and registration_mode<>'public')
) select check_name,case when passed then 'PASS' else 'CHECK' end as result from checks order by check_name;
