-- Phase 20 final configuration review; no data writes.
with expected(name) as (values ('admins'),('progress'),('tasks'),('submissions'),('hub_profiles'),('hub_referrals'),('hub_settings'),('hub_announcements'),('hub_reviews'),('hub_deletion_requests'),('hub_growth_daily'),('hub_mentor_requests'),('hub_events'),('hub_portfolio'),('hub_readiness'),('hub_content_plans'),('hub_feedback'),('hub_audit'),('hub_launch_controls'),('hub_launch_checklist'),('hub_regions'),('hub_member_regions'),('hub_discussions'),('hub_library'),('hub_community_reports'),('hub_polls'),('hub_poll_votes'),('hub_program_members'),('hub_team_leaders'),('hub_score_rules'),('hub_campaigns'),('hub_campaign_members'),('hub_event_attendance'),('hub_team_announcements'),('hub_preferences20'),('hub_bookmarks20'),('hub_learning_days20')),
checks as (
 select 'RLS: '||name as check_name,coalesce((select c.relrowsecurity from pg_catalog.pg_class c where c.oid=to_regclass('public.'||name)),false) as passed from expected
 union all select 'Anonymous cannot read: '||name,not coalesce(has_any_column_privilege('anon',to_regclass('public.'||name),'SELECT'),true) from expected where name<>'hub_launch_controls'
 union all select 'Search view uses caller permissions',exists(select 1 from pg_catalog.pg_class c where c.oid='public.hub_search_content20'::regclass and 'security_invoker=true'=any(c.reloptions))
 union all select 'Anonymous cannot search',not has_function_privilege('anon','public.hub_search20(text)','EXECUTE')
 union all select 'Anonymous cannot read inbox',not has_function_privilege('anon','public.hub_inbox20()','EXECUTE')
 union all select 'Anonymous cannot record learning',not has_function_privilege('anon','public.hub_practice20(int)','EXECUTE')
 union all select 'Clients cannot insert learning dates',not has_any_column_privilege('authenticated','public.hub_learning_days20','INSERT')
 union all select 'Clients cannot directly update learning days',not has_any_column_privilege('authenticated','public.hub_learning_days20','UPDATE')
 union all select 'Clients cannot directly modify preferences',not has_any_column_privilege('authenticated','public.hub_preferences20','INSERT,UPDATE')
 union all select 'Client cannot insert submission timestamps',not has_column_privilege('authenticated','public.submissions','created_at','INSERT')
 union all select 'Client cannot modify admin table',not has_any_column_privilege('authenticated','public.admins','INSERT,UPDATE') and not has_table_privilege('authenticated','public.admins','DELETE')
 union all select 'Internal scoring helper private',not has_function_privilege('authenticated','public.hub_score_rows(date,date)','EXECUTE')
 union all select 'Unthrottled traffic recording disabled',not has_function_privilege('anon','public.hub_growth_record(text,text)','EXECUTE') and not has_function_privilege('authenticated','public.hub_growth_record(text,text)','EXECUTE')
 union all select 'Public signup not enabled',exists(select 1 from public.hub_launch_controls where id=1 and registration_mode<>'public')
) select check_name,case when passed then 'PASS' else 'CHECK' end as result from checks order by check_name;
