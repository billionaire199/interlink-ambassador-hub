-- Phase 18 read-only configuration checks. This does not verify live role isolation.
with expected(name) as (values ('hub_regions'),('hub_member_regions'),('hub_discussions'),('hub_library'),('hub_community_reports'),('hub_polls'),('hub_poll_votes')),
checks as (
select 'RLS: '||name as check_name,coalesce((select c.relrowsecurity from pg_catalog.pg_class c where c.oid=to_regclass('public.'||name)),false) as passed from expected
union all select 'Anonymous cannot read: '||name,not coalesce(has_any_column_privilege('anon',to_regclass('public.'||name),'SELECT'),true) from expected
union all select 'No member direct moderation of discussions',not has_column_privilege('authenticated','public.hub_discussions','status','UPDATE')
union all select 'No member direct moderation of library',not has_column_privilege('authenticated','public.hub_library','status','UPDATE')
union all select 'No direct member votes',not has_any_column_privilege('authenticated','public.hub_poll_votes','INSERT')
union all select 'Anonymous cannot invoke directory',not has_function_privilege('anon','public.hub_directory()','EXECUTE')
union all select 'Anonymous cannot invoke regional analytics',not has_function_privilege('anon','public.hub_regional_metrics()','EXECUTE')
union all select 'Anonymous cannot moderate',not has_function_privilege('anon','public.hub_moderate_content(text,bigint,text)','EXECUTE')
union all select 'Author IDs not directly readable',not has_column_privilege('authenticated','public.hub_discussions','author_id','SELECT') and not has_column_privilege('authenticated','public.hub_library','author_id','SELECT')
union all select 'Public enrollment not enabled',exists(select 1 from public.hub_launch_controls where id=1 and registration_mode<>'public')
)
select check_name,case when passed then 'PASS' else 'CHECK' end as result from checks order by check_name;
