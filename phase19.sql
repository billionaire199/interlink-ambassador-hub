-- Phase 19: internal participation program. Not official ambassador verification.
begin;
create table if not exists public.hub_program_members (
 user_id uuid primary key references auth.users(id) on delete cascade,
 nickname text not null check(char_length(btrim(nickname)) between 2 and 40),
 ranking_visible boolean not null default false,
 status text not null default 'active' check(status in ('active','paused')),
 created_at timestamptz not null default now()
);
create table if not exists public.hub_team_leaders (
 user_id uuid primary key references public.hub_program_members(user_id) on delete cascade,
 region text not null references public.hub_regions(code) check(region<>'unassigned')
);
create table if not exists public.hub_score_rules (
 id int primary key check(id=1), approved_points int not null default 10 check(approved_points between 0 and 100),
 attendance_points int not null default 5 check(attendance_points between 0 and 100)
);
insert into public.hub_score_rules(id) values(1) on conflict do nothing;
create table if not exists public.hub_campaigns (
 id bigint generated always as identity primary key,
 title text not null check(char_length(btrim(title)) between 1 and 120),
 description text not null check(char_length(btrim(description)) between 1 and 1000),
 region text references public.hub_regions(code) check(region<>'unassigned'),
 starts_on date not null, ends_on date not null, closed boolean not null default false,
 check(ends_on>=starts_on and ends_on-starts_on<=366)
);
create table if not exists public.hub_campaign_members (
 campaign_id bigint references public.hub_campaigns(id) on delete cascade,
 user_id uuid references public.hub_program_members(user_id) on delete cascade,
 joined_at timestamptz not null default now(), primary key(campaign_id,user_id)
);
create table if not exists public.hub_event_attendance (
 event_id bigint references public.hub_events(id) on delete cascade,
 user_id uuid references public.hub_program_members(user_id) on delete cascade,
 registered_at timestamptz not null default now(),
 attended_at timestamptz, primary key(event_id,user_id)
);
create table if not exists public.hub_team_announcements (
 id bigint generated always as identity primary key,
 region text not null references public.hub_regions(code) check(region<>'unassigned'),
 author_id uuid references auth.users(id) on delete set null,
 title text not null check(char_length(btrim(title)) between 1 and 120),
 body text not null check(char_length(btrim(body)) between 1 and 1500),
 status text not null default 'pending' check(status in ('pending','approved','rejected','hidden')),
 created_at timestamptz not null default now()
);
create index if not exists hub_campaign_member_user on public.hub_campaign_members(user_id);
create index if not exists hub_attendance_user on public.hub_event_attendance(user_id,attended_at);
create index if not exists hub_team_ann_region on public.hub_team_announcements(region,status,id desc);
create index if not exists hub_reviews_period on public.hub_reviews(reviewed_at) where status='approved';
do $p19$
declare t text;
begin
 foreach t in array array['hub_program_members','hub_team_leaders','hub_score_rules','hub_campaigns','hub_campaign_members','hub_event_attendance','hub_team_announcements'] loop
  execute format('alter table public.%I enable row level security',t);
  execute format('revoke all on public.%I from public,anon,authenticated',t);
 end loop;
end $p19$;
-- Read access is explicit; all mutations use checked RPCs, not direct table grants.
grant select on public.hub_program_members,public.hub_team_leaders,public.hub_score_rules,public.hub_campaigns,public.hub_campaign_members,public.hub_event_attendance to authenticated;
grant select(id,region,title,body,status,created_at) on public.hub_team_announcements to authenticated;
create or replace function public.hub_program_active() returns boolean language sql stable security definer set search_path='' as $p19$
 select exists(select 1 from public.hub_program_members m where m.user_id=auth.uid() and m.status='active')
$p19$;
create or replace function public.hub_leads_region(p_region text) returns boolean language sql stable security definer set search_path='' as $p19$
 select exists(select 1 from public.hub_team_leaders l join public.hub_member_regions r on r.user_id=l.user_id and r.region=l.region join public.hub_program_members m on m.user_id=l.user_id and m.status='active' where l.user_id=auth.uid() and l.region=p_region)
$p19$;
create or replace function public.hub_is_admin19() returns boolean language sql stable security invoker set search_path='' as $p19$
 select exists(select 1 from public.admins where id=auth.uid())
$p19$;
drop policy if exists hub_program_own on public.hub_program_members;
create policy hub_program_own on public.hub_program_members for select to authenticated using(user_id=auth.uid());
drop policy if exists hub_leader_own on public.hub_team_leaders;
create policy hub_leader_own on public.hub_team_leaders for select to authenticated using(user_id=auth.uid());
drop policy if exists hub_score_read on public.hub_score_rules;
create policy hub_score_read on public.hub_score_rules for select to authenticated using(true);
drop policy if exists hub_campaign_read on public.hub_campaigns;
create policy hub_campaign_read on public.hub_campaigns for select to authenticated using(region is null or public.hub_is_admin19() or exists(select 1 from public.hub_member_regions r where r.user_id=auth.uid() and r.region=hub_campaigns.region));
drop policy if exists hub_campaign_members_own on public.hub_campaign_members;
create policy hub_campaign_members_own on public.hub_campaign_members for select to authenticated using(user_id=auth.uid());
drop policy if exists hub_attendance_own on public.hub_event_attendance;
create policy hub_attendance_own on public.hub_event_attendance for select to authenticated using(user_id=auth.uid());
drop policy if exists hub_team_ann_read on public.hub_team_announcements;
create policy hub_team_ann_read on public.hub_team_announcements for select to authenticated using(public.hub_is_admin19() or author_id=auth.uid() or (status='approved' and exists(select 1 from public.hub_member_regions r where r.user_id=auth.uid() and r.region=hub_team_announcements.region)));
create or replace function public.hub_program_save(p_nickname text,p_visible boolean) returns void language plpgsql security definer set search_path='' as $p19$
begin
 if auth.uid() is null or not public.hub_writes_allowed() then raise exception 'Participation unavailable' using errcode='42501'; end if;
 insert into public.hub_program_members(user_id,nickname,ranking_visible) values(auth.uid(),btrim(p_nickname),p_visible)
 on conflict(user_id) do update set nickname=excluded.nickname,ranking_visible=excluded.ranking_visible;
end $p19$;
create or replace function public.hub_program_admin_list(p_offset int) returns table(user_id uuid,nickname text,status text,region text,leader_region text) language plpgsql stable security definer set search_path='' as $p19$
begin
 if not public.hub_is_admin19() then raise exception 'Administrator required' using errcode='42501'; end if;
 return query select m.user_id,m.nickname,m.status,r.region,l.region from public.hub_program_members m left join public.hub_member_regions r on r.user_id=m.user_id left join public.hub_team_leaders l on l.user_id=m.user_id order by m.created_at desc,m.user_id limit 100 offset greatest(0,coalesce(p_offset,0));
end $p19$;
create or replace function public.hub_program_manage(p_user uuid,p_status text,p_leader boolean) returns void language plpgsql security definer set search_path='' as $p19$
declare reg text;
begin
 if not public.hub_is_admin19() then raise exception 'Administrator required' using errcode='42501'; end if;
 if p_status is null or p_status not in ('active','paused') or p_leader is null then raise exception 'Invalid status'; end if;
 update public.hub_program_members set status=p_status where user_id=p_user;
 if not found then raise exception 'Member not found'; end if;
 if p_leader and p_status='active' then
  select region into reg from public.hub_member_regions where user_id=p_user for update;
  if reg is null or reg='unassigned' then raise exception 'Select a region first'; end if;
  insert into public.hub_team_leaders(user_id,region) values(p_user,reg) on conflict(user_id) do update set region=excluded.region;
 else delete from public.hub_team_leaders where user_id=p_user;
 end if;
end $p19$;
create or replace function public.hub_score_config(p_approved int,p_attendance int) returns void language plpgsql security definer set search_path='' as $p19$
begin
 if not public.hub_is_admin19() then raise exception 'Administrator required' using errcode='42501'; end if;
 update public.hub_score_rules set approved_points=p_approved,attendance_points=p_attendance where id=1;
end $p19$;
-- Score snapshots use current approved reviews and confirmed attendance, current weights.
create or replace function public.hub_score_rows(p_start date,p_end date) returns table(member_id uuid,approved bigint,attended bigint,points bigint) language sql stable security definer set search_path='' as $p19$
 with a as (select s.user_id,count(*) n from public.submissions s join public.hub_reviews r on r.submission_id=s.id where r.status='approved' and r.reviewed_at>=p_start::timestamp at time zone 'UTC' and r.reviewed_at<p_end::timestamp at time zone 'UTC' group by s.user_id),
 e as (select x.user_id,count(*) n from public.hub_event_attendance x join public.hub_events ev on ev.id=x.event_id where not ev.cancelled and x.attended_at>=p_start::timestamp at time zone 'UTC' and x.attended_at<p_end::timestamp at time zone 'UTC' group by x.user_id)
 select m.user_id,coalesce(a.n,0),coalesce(e.n,0),coalesce(a.n,0)*w.approved_points+coalesce(e.n,0)*w.attendance_points from public.hub_program_members m cross join public.hub_score_rules w left join a on a.user_id=m.user_id left join e on e.user_id=m.user_id where m.status='active' and w.id=1
$p19$;
create or replace function public.hub_rank19(p_start date,p_end date) returns table(nickname text,points bigint,approved bigint,attended bigint) language plpgsql stable security definer set search_path='' as $p19$
begin
 if auth.uid() is null or p_start is null or p_end is null or p_end<=p_start or p_end-p_start>366 then raise exception 'Invalid range'; end if;
 return query select m.nickname,s.points,s.approved,s.attended from public.hub_score_rows(p_start,p_end) s join public.hub_program_members m on m.user_id=s.member_id where m.ranking_visible and s.points>0 order by s.points desc,m.nickname,m.user_id limit 100;
end $p19$;
create or replace function public.hub_my_score19(p_start date,p_end date) returns jsonb language plpgsql stable security definer set search_path='' as $p19$
begin
 if auth.uid() is null or p_start is null or p_end is null or p_end<=p_start or p_end-p_start>366 then raise exception 'Invalid range'; end if;
 return coalesce((select jsonb_build_object('points',s.points,'approved',s.approved,'attended',s.attended) from public.hub_score_rows(p_start,p_end) s where s.member_id=auth.uid()),jsonb_build_object('points',0,'approved',0,'attended',0));
end $p19$;
create or replace function public.hub_campaign_create(p_title text,p_description text,p_region text,p_start date,p_end date) returns void language plpgsql security definer set search_path='' as $p19$
begin
 if not public.hub_is_admin19() then raise exception 'Administrator required' using errcode='42501'; end if;
 insert into public.hub_campaigns(title,description,region,starts_on,ends_on) values(btrim(p_title),btrim(p_description),p_region,p_start,p_end);
end $p19$;
create or replace function public.hub_campaign_close(p_id bigint) returns void language plpgsql security definer set search_path='' as $p19$
begin
 if not public.hub_is_admin19() then raise exception 'Administrator required' using errcode='42501'; end if;
 update public.hub_campaigns set closed=true where id=p_id;
end $p19$;
create or replace function public.hub_campaign_join(p_id bigint) returns void language plpgsql security definer set search_path='' as $p19$
declare c public.hub_campaigns%rowtype; d date:=(now() at time zone 'UTC')::date;
begin
 if not public.hub_program_active() or not public.hub_writes_allowed() then raise exception 'Active participation required' using errcode='42501'; end if;
 select * into c from public.hub_campaigns where id=p_id for update;
 if not found or c.closed or d<c.starts_on or d>c.ends_on or (c.region is not null and not exists(select 1 from public.hub_member_regions r where r.user_id=auth.uid() and r.region=c.region)) then raise exception 'Campaign unavailable'; end if;
 insert into public.hub_campaign_members(campaign_id,user_id) values(p_id,auth.uid()) on conflict do nothing;
end $p19$;
create or replace function public.hub_event_register(p_id bigint) returns void language plpgsql security definer set search_path='' as $p19$
declare e public.hub_events%rowtype;
begin
 if not public.hub_program_active() or not public.hub_writes_allowed() then raise exception 'Active participation required' using errcode='42501'; end if;
 select * into e from public.hub_events where id=p_id for update;
 if not found or e.cancelled or e.ends_at<=now() then raise exception 'Event unavailable'; end if;
 insert into public.hub_event_attendance(event_id,user_id) values(p_id,auth.uid()) on conflict do nothing;
end $p19$;
create or replace function public.hub_attendance_roster(p_event bigint,p_offset int) returns table(user_id uuid,nickname text,registered_at timestamptz,attended_at timestamptz) language plpgsql stable security definer set search_path='' as $p19$
begin
 if not public.hub_is_admin19() then raise exception 'Administrator required' using errcode='42501'; end if;
 return query select a.user_id,m.nickname,a.registered_at,a.attended_at from public.hub_event_attendance a join public.hub_program_members m on m.user_id=a.user_id where a.event_id=p_event order by a.registered_at,a.user_id limit 100 offset greatest(0,coalesce(p_offset,0));
end $p19$;
create or replace function public.hub_attendance_mark(p_event bigint,p_user uuid,p_attended boolean) returns void language plpgsql security definer set search_path='' as $p19$
declare e public.hub_events%rowtype;
begin
 if not public.hub_is_admin19() or p_attended is null then raise exception 'Administrator required' using errcode='42501'; end if;
 select * into e from public.hub_events where id=p_event for update;
 if not found or (p_attended and (e.cancelled or e.starts_at>now())) then raise exception 'Attendance not available'; end if;
 update public.hub_event_attendance set attended_at=case when p_attended then coalesce(attended_at,now()) else null end where event_id=p_event and user_id=p_user;
 if not found then raise exception 'Registration not found'; end if;
end $p19$;
create or replace function public.hub_team_post(p_region text,p_title text,p_body text) returns void language plpgsql security definer set search_path='' as $p19$
begin
 if not public.hub_writes_allowed() or not (public.hub_is_admin19() or public.hub_leads_region(p_region)) then raise exception 'Regional leader required' using errcode='42501'; end if;
 insert into public.hub_team_announcements(region,author_id,title,body,status) values(p_region,auth.uid(),btrim(p_title),btrim(p_body),'pending');
end $p19$;
create or replace function public.hub_team_review(p_id bigint,p_status text) returns void language plpgsql security definer set search_path='' as $p19$
begin
 if not public.hub_is_admin19() then raise exception 'Administrator required' using errcode='42501'; end if;
 if p_status is null or p_status not in ('approved','rejected','hidden') then raise exception 'Invalid status'; end if;
 update public.hub_team_announcements set status=p_status where id=p_id;
end $p19$;
create or replace function public.hub_team_snapshot() returns jsonb language plpgsql stable security definer set search_path='' as $p19$
declare reg text;
begin
 select region into reg from public.hub_team_leaders where user_id=auth.uid();
 if reg is null or not public.hub_leads_region(reg) then return null; end if;
 return jsonb_build_object('region',reg,'members',(select count(*) from public.hub_member_regions r join public.hub_program_members m on m.user_id=r.user_id where r.region=reg and m.status='active'),'campaigns',(select count(*) from public.hub_campaigns c where c.region=reg and not c.closed and (now() at time zone 'UTC')::date between c.starts_on and c.ends_on),'pending_announcements',(select count(*) from public.hub_team_announcements a where a.region=reg and a.status='pending'));
end $p19$;
create or replace function public.hub_report19(p_start date,p_end date) returns jsonb language plpgsql stable security definer set search_path='' as $p19$
begin
 if not public.hub_is_admin19() then raise exception 'Administrator required' using errcode='42501'; end if;
 if p_start is null or p_end is null or p_end<=p_start or p_end-p_start>366 then raise exception 'Invalid reporting window'; end if;
 return jsonb_build_object('active_members',(select count(*) from public.hub_program_members where status='active'),
 'paused_members',(select count(*) from public.hub_program_members where status='paused'),
 'approved',(select coalesce(sum(s.approved),0) from public.hub_score_rows(p_start,p_end) s),
 'attended',(select coalesce(sum(s.attended),0) from public.hub_score_rows(p_start,p_end) s),
 'points',(select coalesce(sum(s.points),0) from public.hub_score_rows(p_start,p_end) s),
 'campaigns',(select coalesce(jsonb_agg(to_jsonb(q)),'[]'::jsonb) from (select c.id,c.title,c.region,count(cm.user_id) filter(where cm.joined_at>=p_start::timestamp at time zone 'UTC' and cm.joined_at<p_end::timestamp at time zone 'UTC') as joins from public.hub_campaigns c left join public.hub_campaign_members cm on cm.campaign_id=c.id where c.starts_on<p_end and c.ends_on>=p_start group by c.id order by c.id desc limit 200) q));
end $p19$;
-- Internal helpers inaccessible directly except for policy helpers. Explicitly revoke defaults.
revoke all on function public.hub_score_rows(date,date),public.hub_program_active(),public.hub_leads_region(text),public.hub_is_admin19(),public.hub_program_save(text,boolean),public.hub_program_admin_list(int),public.hub_program_manage(uuid,text,boolean),public.hub_score_config(int,int),public.hub_rank19(date,date),public.hub_my_score19(date,date),public.hub_campaign_create(text,text,text,date,date),public.hub_campaign_close(bigint),public.hub_campaign_join(bigint),public.hub_event_register(bigint),public.hub_attendance_roster(bigint,int),public.hub_attendance_mark(bigint,uuid,boolean),public.hub_team_post(text,text,text),public.hub_team_review(bigint,text),public.hub_team_snapshot(),public.hub_report19(date,date) from public,anon,authenticated;
grant execute on function public.hub_is_admin19(),public.hub_program_save(text,boolean),public.hub_program_admin_list(int),public.hub_program_manage(uuid,text,boolean),public.hub_score_config(int,int),public.hub_rank19(date,date),public.hub_my_score19(date,date),public.hub_campaign_create(text,text,text,date,date),public.hub_campaign_close(bigint),public.hub_campaign_join(bigint),public.hub_event_register(bigint),public.hub_attendance_roster(bigint,int),public.hub_attendance_mark(bigint,uuid,boolean),public.hub_team_post(text,text,text),public.hub_team_review(bigint,text),public.hub_team_snapshot(),public.hub_report19(date,date) to authenticated;
do $p19$
declare t text;
begin
 foreach t in array array['hub_program_members','hub_team_leaders','hub_score_rules','hub_campaigns','hub_event_attendance','hub_team_announcements'] loop
 execute format('drop trigger if exists hub_admin_audit_trigger on public.%I',t);
 execute format('create trigger hub_admin_audit_trigger after insert or update or delete on public.%I for each row execute function public.hub_log_admin_action()',t);
 end loop;
end $p19$;
-- Reset launch attestations affected by this release.
update public.hub_launch_checklist set verified=false,note='Re-test Phase 19 permissions and browser flows.',updated_at=now(),updated_by=null where item in ('role_isolation','browser');
update public.hub_launch_controls set registration_mode='closed' where id=1 and registration_mode='public';
create or replace function public.hub_system_health()
returns jsonb language plpgsql stable security definer set search_path='' as $p19$
declare expected text[]:=array['admins','progress','tasks','submissions','hub_profiles','hub_referrals','hub_settings','hub_announcements','hub_reviews','hub_deletion_requests','hub_growth_daily','hub_mentor_requests','hub_events','hub_portfolio','hub_readiness','hub_content_plans','hub_feedback','hub_audit','hub_launch_controls','hub_launch_checklist','hub_regions','hub_member_regions','hub_discussions','hub_library','hub_community_reports','hub_polls','hub_poll_votes','hub_program_members','hub_team_leaders','hub_score_rules','hub_campaigns','hub_campaign_members','hub_event_attendance','hub_team_announcements'];
begin
 if not exists(select 1 from public.admins where id=auth.uid()) then raise exception 'Administrator required' using errcode='42501'; end if;
 return jsonb_build_object('checked_at',now(),'tables_expected',cardinality(expected),
 'tables_with_rls',(select count(*) from pg_catalog.pg_class c join pg_catalog.pg_namespace n on n.oid=c.relnamespace where n.nspname='public' and c.relname=any(expected) and c.relkind='r' and c.relrowsecurity),
 'admins',(select count(*) from public.admins),'verified_items',(select count(*) from public.hub_launch_checklist where verified),
 'registration_mode',(select registration_mode from public.hub_launch_controls where id=1),'maintenance',(select maintenance from public.hub_launch_controls where id=1),
 'pending_deletion_requests',(select count(*) from public.hub_deletion_requests),'open_feedback',(select count(*) from public.hub_feedback where status='open'),'pending_mentorship',(select count(*) from public.hub_mentor_requests where status='pending'));
end $p19$;
-- Revoke a regional delegation as soon as its member changes their region.
create or replace function public.hub_revoke_changed_leader() returns trigger language plpgsql security definer set search_path='' as $p19$
begin
 if tg_op='DELETE' then delete from public.hub_team_leaders where user_id=old.user_id; return old; end if;
 if new.region is distinct from old.region then delete from public.hub_team_leaders where user_id=old.user_id; end if;
 return new;
end $p19$;
revoke all on function public.hub_revoke_changed_leader() from public,anon,authenticated;
drop trigger if exists hub_region_revoke_leader on public.hub_member_regions;
create trigger hub_region_revoke_leader after update of region or delete on public.hub_member_regions for each row execute function public.hub_revoke_changed_leader();
commit;
