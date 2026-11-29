-- Phase 20. Private personalization, accessible content search and learning activity.
begin;
create table if not exists public.hub_preferences20 (
 user_id uuid primary key references auth.users(id) on delete cascade,
 onboarding_step int not null default 0 check(onboarding_step between 0 and 4),
 notify_announcements boolean not null default true,
 notify_reviews boolean not null default true,
 notify_mentorship boolean not null default true,
 notify_teams boolean not null default true,
 read_through timestamptz not null default '1970-01-01 00:00:00+00'
);
create table if not exists public.hub_bookmarks20 (
 user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
 kind text not null check(kind in ('library','discussion','announcement','task','event','campaign','team')),
 item_id bigint not null check(item_id>0),
 created_at timestamptz not null default now(),
 primary key(user_id,kind,item_id)
);
create table if not exists public.hub_learning_days20 (
 user_id uuid not null references auth.users(id) on delete cascade,
 day date not null, first_at timestamptz not null default now(),
 primary key(user_id,day)
);
do $p20$
declare t text;
begin
 foreach t in array array['hub_preferences20','hub_bookmarks20','hub_learning_days20'] loop
 execute format('alter table public.%I enable row level security',t);
 execute format('revoke all on public.%I from public,anon,authenticated',t);
 execute format('grant select on public.%I to authenticated',t);
 execute format('drop policy if exists hub_private20 on public.%I',t);
 execute format('create policy hub_private20 on public.%I for select to authenticated using(user_id=auth.uid())',t);
 end loop;
end $p20$;
-- View runs as the caller, not the owner. Existing RLS and column grants remain in force.
create or replace view public.hub_search_content20 with (security_invoker=true) as
 select 'library'::text kind,l.id item_id,l.title,left(l.description,500) excerpt,'Content library'::text route,l.created_at sort_at from public.hub_library l where l.status='approved'
 union all select 'discussion',d.id,d.topic,left(d.body,500),'Forum',d.created_at from public.hub_discussions d where d.status='approved' and d.parent_id is null
 union all select 'announcement',a.id,a.title,left(a.body,500),'Announcements',a.created_at from public.hub_announcements a
 union all select 'task',t.id,t.title,left(t.description,500),case when t.challenge_date is null then 'Tasks' else 'Daily challenge' end,coalesce(t.challenge_date::timestamp at time zone 'UTC','1970-01-01'::timestamptz) from public.tasks t where t.challenge_date is null or t.challenge_date=(now() at time zone 'UTC')::date
 union all select 'event',e.id,e.title,left(e.description,500),'Events',e.starts_at from public.hub_events e where not e.cancelled and e.ends_at>now()
 union all select 'campaign',c.id,c.title,left(c.description,500),'Campaigns',c.starts_on::timestamp at time zone 'UTC' from public.hub_campaigns c where not c.closed and c.ends_on>=(now() at time zone 'UTC')::date
 union all select 'team',a.id,a.title,left(a.body,500),'Team leadership',a.created_at from public.hub_team_announcements a where a.status='approved';
revoke all on public.hub_search_content20 from public,anon,authenticated;
grant select on public.hub_search_content20 to authenticated;
create or replace function public.hub_search20(p_query text) returns table(kind text,item_id bigint,title text,excerpt text,route text) language sql stable security invoker set search_path='' as $p20$
 select c.kind,c.item_id,c.title,c.excerpt,c.route from public.hub_search_content20 c where auth.uid() is not null and char_length(btrim(p_query)) between 2 and 100 and (strpos(lower(c.title),lower(btrim(p_query)))>0 or strpos(lower(c.excerpt),lower(btrim(p_query)))>0) order by (strpos(lower(c.title),lower(btrim(p_query)))>0) desc,c.sort_at desc,c.kind,c.item_id desc limit 60
$p20$;
grant insert(kind,item_id),delete on public.hub_bookmarks20 to authenticated;
drop policy if exists hub_bookmark_add20 on public.hub_bookmarks20;
create policy hub_bookmark_add20 on public.hub_bookmarks20 for insert to authenticated with check(user_id=auth.uid() and public.hub_writes_allowed() and exists(select 1 from public.hub_search_content20 c where c.kind=hub_bookmarks20.kind and c.item_id=hub_bookmarks20.item_id));
drop policy if exists hub_bookmark_remove20 on public.hub_bookmarks20;
create policy hub_bookmark_remove20 on public.hub_bookmarks20 for delete to authenticated using(user_id=auth.uid() and public.hub_writes_allowed());
create or replace function public.hub_saved20() returns table(kind text,item_id bigint,title text,excerpt text,route text,available boolean) language sql stable security invoker set search_path='' as $p20$
 select b.kind,b.item_id,c.title,c.excerpt,c.route,c.item_id is not null from public.hub_bookmarks20 b left join public.hub_search_content20 c on c.kind=b.kind and c.item_id=b.item_id where b.user_id=auth.uid() order by b.created_at desc,b.kind,b.item_id limit 100
$p20$;
create or replace function public.hub_save_preferences20(p_step int,p_ann boolean,p_reviews boolean,p_mentor boolean,p_teams boolean) returns void language plpgsql security definer set search_path='' as $p20$
begin
 if auth.uid() is null or not public.hub_writes_allowed() then raise exception 'Settings unavailable' using errcode='42501'; end if;
 insert into public.hub_preferences20(user_id,onboarding_step,notify_announcements,notify_reviews,notify_mentorship,notify_teams) values(auth.uid(),p_step,p_ann,p_reviews,p_mentor,p_teams)
 on conflict(user_id) do update set onboarding_step=excluded.onboarding_step,notify_announcements=excluded.notify_announcements,notify_reviews=excluded.notify_reviews,notify_mentorship=excluded.notify_mentorship,notify_teams=excluded.notify_teams;
end $p20$;
-- In-app unread watermark, scoped to the account. Explicit owner filters even for administrators.
alter table public.hub_team_announcements add column if not exists published_at timestamptz;
grant select(published_at) on public.hub_team_announcements to authenticated;
create or replace function public.hub_inbox20() returns jsonb language sql stable security invoker set search_path='' as $p20$
 with settings as (select coalesce(p.notify_announcements,true) ann,coalesce(p.notify_reviews,true) rev,coalesce(p.notify_mentorship,true) mentor,coalesce(p.notify_teams,true) teams,coalesce(p.read_through,'1970-01-01'::timestamptz) cutoff from (select 1) x left join public.hub_preferences20 p on p.user_id=auth.uid()),
 items as (
 select 'announcement'::text kind,a.id item_id,a.title,left(a.body,800) body,a.created_at stamp,'Announcements'::text route from public.hub_announcements a,settings s where s.ann
 union all select 'review',r.submission_id,'Submission '||r.status,left(r.feedback,800),r.reviewed_at,'Tasks' from public.hub_reviews r join public.submissions x on x.id=r.submission_id cross join settings s where s.rev and x.user_id=auth.uid()
 union all select 'mentorship',m.id,'Mentorship: '||m.status,left(m.reply,800),m.updated_at,'Mentorship' from public.hub_mentor_requests m,settings s where s.mentor and m.user_id=auth.uid() and m.status in ('answered','closed')
 union all select 'team',a.id,a.title,left(a.body,800),coalesce(a.published_at,a.created_at),'Team leadership' from public.hub_team_announcements a,settings s where s.teams and a.status='approved' and exists(select 1 from public.hub_member_regions r where r.user_id=auth.uid() and r.region=a.region)
 ), recent as (select i.*,i.stamp>s.cutoff unread from items i cross join settings s order by i.stamp desc,i.kind,i.item_id desc limit 50)
 select jsonb_build_object('snapshot_at',now(),'unread',(select count(*) from items i,settings s where i.stamp>s.cutoff),'items',coalesce((select jsonb_agg(to_jsonb(r) order by r.stamp desc,r.kind,r.item_id desc) from recent r),'[]'::jsonb)) where auth.uid() is not null
$p20$;
create or replace function public.hub_mark_read20(p_through timestamptz) returns void language plpgsql security definer set search_path='' as $p20$
begin
 if auth.uid() is null or not public.hub_writes_allowed() or p_through is null then raise exception 'Inbox unavailable' using errcode='42501'; end if;
 insert into public.hub_preferences20(user_id,read_through) values(auth.uid(),least(now(),p_through)) on conflict(user_id) do update set read_through=greatest(public.hub_preferences20.read_through,excluded.read_through);
end $p20$;
-- Publication time fixes team announcements becoming unread only when approved.
-- Column and grant were added above before the inbox function.
create or replace function public.hub_stamp_team20() returns trigger language plpgsql security invoker set search_path='' as $p20$
begin
 if new.status='approved' and old.status is distinct from new.status then new.published_at=now(); end if;
 return new;
end $p20$;
drop trigger if exists hub_stamp_team20_trigger on public.hub_team_announcements;
create trigger hub_stamp_team20_trigger before update of status on public.hub_team_announcements for each row execute function public.hub_stamp_team20();
-- Record genuine app practice events from this release only; no historical backfill.
create or replace function public.hub_learning_record20() returns trigger language plpgsql security definer set search_path='' as $p20$
begin
 insert into public.hub_learning_days20(user_id,day) values(new.user_id,(now() at time zone 'UTC')::date) on conflict do nothing;
 return new;
end $p20$;
drop trigger if exists hub_learning_record20_trigger on public.progress;
create trigger hub_learning_record20_trigger after insert on public.progress for each row execute function public.hub_learning_record20();
create or replace function public.hub_practice20(p_lesson int) returns void language plpgsql security definer set search_path='' as $p20$
begin
 if auth.uid() is null or not public.hub_writes_allowed() or p_lesson is null or p_lesson not between 0 and 6 then raise exception 'Practice unavailable' using errcode='42501'; end if;
 insert into public.progress(user_id,lesson) values(auth.uid(),p_lesson) on conflict do nothing;
 insert into public.hub_learning_days20(user_id,day) values(auth.uid(),(now() at time zone 'UTC')::date) on conflict do nothing;
end $p20$;
create or replace function public.hub_dashboard20() returns jsonb language sql stable security invoker set search_path='' as $p20$
 with days as (select day,row_number() over(order by day)::int n from public.hub_learning_days20 where user_id=auth.uid()),streak_groups as (select min(day) first_day,max(day) last_day,count(*) n from days group by day-n),d as (select (now() at time zone 'UTC')::date today)
 select jsonb_build_object('current_streak',coalesce((select g.n from streak_groups g,d where g.last_day in (d.today,d.today-1) order by g.last_day desc limit 1),0),'longest_streak',coalesce((select max(n) from streak_groups),0),'learning_days',(select count(*) from days),'bookmarks',(select count(*) from public.hub_bookmarks20 where user_id=auth.uid()),'portfolio',(select count(*) from public.hub_portfolio where user_id=auth.uid()),'submissions',(select count(*) from public.submissions where user_id=auth.uid()),'onboarding_step',coalesce((select onboarding_step from public.hub_preferences20 where user_id=auth.uid()),0)) where auth.uid() is not null
$p20$;
create or replace function public.hub_timeline20() returns table(kind text,title text,stamp timestamptz,route text) language sql stable security invoker set search_path='' as $p20$
 with x as (
 select 'learning'::text kind,'Learning practice (UTC)'::text title,d.first_at stamp,'Academy'::text route from public.hub_learning_days20 d where d.user_id=auth.uid()
 union all select 'submission','Submitted: '||t.title,s.created_at,'Tasks' from public.submissions s join public.tasks t on t.id=s.task_id where s.user_id=auth.uid()
 union all select 'portfolio',p.title,p.created_at,'Portfolio' from public.hub_portfolio p where p.user_id=auth.uid()
 union all select 'campaign','Joined: '||c.title,m.joined_at,'Campaigns' from public.hub_campaign_members m join public.hub_campaigns c on c.id=m.campaign_id where m.user_id=auth.uid()
 union all select 'event','Registered: '||e.title,a.registered_at,'Event attendance' from public.hub_event_attendance a join public.hub_events e on e.id=a.event_id where a.user_id=auth.uid()
 union all select 'attendance','Attendance confirmed: '||e.title,a.attended_at,'Event attendance' from public.hub_event_attendance a join public.hub_events e on e.id=a.event_id where a.user_id=auth.uid() and a.attended_at is not null
 ) select x.kind,x.title,x.stamp,x.route from x where x.stamp is not null order by x.stamp desc,x.kind,x.title limit 100
$p20$;
revoke all on function public.hub_search20(text),public.hub_saved20(),public.hub_save_preferences20(int,boolean,boolean,boolean,boolean),public.hub_inbox20(),public.hub_mark_read20(timestamptz),public.hub_stamp_team20(),public.hub_learning_record20(),public.hub_practice20(int),public.hub_dashboard20(),public.hub_timeline20() from public,anon,authenticated;
grant execute on function public.hub_search20(text),public.hub_saved20(),public.hub_save_preferences20(int,boolean,boolean,boolean,boolean),public.hub_inbox20(),public.hub_mark_read20(timestamptz),public.hub_practice20(int),public.hub_dashboard20(),public.hub_timeline20() to authenticated;
-- Security hardening: future daily challenges not readable by ordinary accounts; regular tasks and today's/past challenges remain.
drop policy if exists tasks_read on public.tasks;
create policy tasks_read on public.tasks for select to authenticated using(challenge_date is null or challenge_date<=(now() at time zone 'UTC')::date or exists(select 1 from public.admins where id=auth.uid()));
-- Disable unthrottled client-writable aggregate counters until independently rate-limited.
revoke execute on function public.hub_growth_record(text,text) from public,anon,authenticated;
-- Reset affected launch attestations; preserve member data.
update public.hub_launch_checklist set verified=false,note='Re-test Phase 20 permissions and browser flows.',updated_at=now(),updated_by=null where item in ('role_isolation','browser','performance');
update public.hub_launch_controls set registration_mode='closed' where id=1 and registration_mode='public';
create or replace function public.hub_system_health()
returns jsonb language plpgsql stable security definer set search_path='' as $p20$
declare expected text[]:=array['admins','progress','tasks','submissions','hub_profiles','hub_referrals','hub_settings','hub_announcements','hub_reviews','hub_deletion_requests','hub_growth_daily','hub_mentor_requests','hub_events','hub_portfolio','hub_readiness','hub_content_plans','hub_feedback','hub_audit','hub_launch_controls','hub_launch_checklist','hub_regions','hub_member_regions','hub_discussions','hub_library','hub_community_reports','hub_polls','hub_poll_votes','hub_program_members','hub_team_leaders','hub_score_rules','hub_campaigns','hub_campaign_members','hub_event_attendance','hub_team_announcements','hub_preferences20','hub_bookmarks20','hub_learning_days20'];
begin
 if not exists(select 1 from public.admins where id=auth.uid()) then raise exception 'Administrator required' using errcode='42501'; end if;
 return jsonb_build_object('checked_at',now(),'tables_expected',cardinality(expected),
 'tables_with_rls',(select count(*) from pg_catalog.pg_class c join pg_catalog.pg_namespace n on n.oid=c.relnamespace where n.nspname='public' and c.relname=any(expected) and c.relkind='r' and c.relrowsecurity),
 'admins',(select count(*) from public.admins),'verified_items',(select count(*) from public.hub_launch_checklist where verified),
 'registration_mode',(select registration_mode from public.hub_launch_controls where id=1),'maintenance',(select maintenance from public.hub_launch_controls where id=1),
 'pending_deletion_requests',(select count(*) from public.hub_deletion_requests),'open_feedback',(select count(*) from public.hub_feedback where status='open'),'pending_mentorship',(select count(*) from public.hub_mentor_requests where status='pending'));
end $p20$;
commit;
