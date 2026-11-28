-- Phase 18: member-only community; content requires moderation before publication.
begin;
create table if not exists public.hub_regions (
 code text primary key check(code in ('north','south','east','west','central','northeast','international','unassigned')),
 label text not null,
 description text not null default '' check(char_length(description)<=500)
);
insert into public.hub_regions(code,label) values ('north','North India'),('south','South India'),('east','East India'),('west','West India'),('central','Central India'),('northeast','Northeast India'),('international','International'),('unassigned','No region selected') on conflict do nothing;
create table if not exists public.hub_member_regions (
 user_id uuid primary key default auth.uid() references auth.users(id) on delete cascade,
 region text not null default 'unassigned' references public.hub_regions(code),
 directory_visible boolean not null default false,
 nickname text not null default '' check(char_length(nickname)<=40),
 bio text not null default '' check(char_length(bio)<=200),
 check(not directory_visible or char_length(btrim(nickname))>=2)
);
create table if not exists public.hub_discussions (
 id bigint generated always as identity primary key,
 author_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
 parent_id bigint references public.hub_discussions(id) on delete cascade,
 topic text not null check(char_length(btrim(topic)) between 1 and 120),
 body text not null check(char_length(btrim(body)) between 1 and 1500),
 status text not null default 'pending' check(status in ('pending','approved','rejected','hidden')),
 created_at timestamptz not null default now()
);
create index if not exists hub_discussions_status_time on public.hub_discussions(status,created_at desc);
create index if not exists hub_discussions_parent on public.hub_discussions(parent_id);
create table if not exists public.hub_library (
 id bigint generated always as identity primary key,
 author_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
 title text not null check(char_length(btrim(title)) between 1 and 120),
 description text not null check(char_length(btrim(description)) between 1 and 600),
 source_url text not null default '' check(char_length(source_url)<=500 and (source_url='' or source_url ~ '^https://[^[:space:]]+$')),
 language text not null default 'en' check(language in ('en','hi','kn')),
 status text not null default 'pending' check(status in ('pending','approved','rejected','hidden')),
 created_at timestamptz not null default now()
);
create table if not exists public.hub_community_reports (
 id bigint generated always as identity primary key,
 reporter_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
 discussion_id bigint references public.hub_discussions(id) on delete cascade,
 library_id bigint references public.hub_library(id) on delete cascade,
 reason text not null check(char_length(btrim(reason)) between 1 and 300),
 status text not null default 'open' check(status in ('open','resolved')),
 created_at timestamptz not null default now(),
 check(num_nonnulls(discussion_id,library_id)=1)
);
create unique index if not exists hub_one_discussion_report on public.hub_community_reports(reporter_id,discussion_id) where discussion_id is not null;
create unique index if not exists hub_one_library_report on public.hub_community_reports(reporter_id,library_id) where library_id is not null;
create table if not exists public.hub_polls (
 id bigint generated always as identity primary key,
 question text not null check(char_length(btrim(question)) between 1 and 160),
 option_a text not null check(char_length(btrim(option_a)) between 1 and 80),
 option_b text not null check(char_length(btrim(option_b)) between 1 and 80),
 option_c text not null default '' check(char_length(option_c)<=80),
 option_d text not null default '' check(char_length(option_d)<=80),
 closed boolean not null default false,
 created_at timestamptz not null default now()
);
create table if not exists public.hub_poll_votes (
 poll_id bigint not null references public.hub_polls(id) on delete cascade,
 voter_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
 choice integer not null check(choice between 1 and 4),
 primary key(poll_id,voter_id)
);
-- All new tables enable RLS; no anonymous access.
do $$
declare t text;
begin
 foreach t in array array['hub_regions','hub_member_regions','hub_discussions','hub_library','hub_community_reports','hub_polls','hub_poll_votes'] loop
  execute format('alter table public.%I enable row level security',t);
  execute format('revoke all on public.%I from public,anon,authenticated',t);
 end loop;
end $$;
grant select on public.hub_regions,public.hub_member_regions,public.hub_discussions,public.hub_library,public.hub_community_reports,public.hub_polls,public.hub_poll_votes to authenticated;
grant insert(region,directory_visible,nickname,bio),update(region,directory_visible,nickname,bio) on public.hub_member_regions to authenticated;
grant insert(parent_id,topic,body) on public.hub_discussions to authenticated;
grant insert(title,description,source_url,language) on public.hub_library to authenticated;
grant insert(discussion_id,library_id,reason) on public.hub_community_reports to authenticated;
grant insert(question,option_a,option_b,option_c,option_d),update(closed) on public.hub_polls to authenticated;
grant update(description) on public.hub_regions to authenticated;
grant usage on sequence public.hub_discussions_id_seq,public.hub_library_id_seq,public.hub_community_reports_id_seq,public.hub_polls_id_seq to authenticated;
-- Column-level read restrictions: do not reveal author/reporter IDs to members.
revoke select on public.hub_discussions,public.hub_library,public.hub_community_reports from authenticated;
grant select(id,parent_id,topic,body,status,created_at) on public.hub_discussions to authenticated;
grant select(id,title,description,source_url,language,status,created_at) on public.hub_library to authenticated;
grant select(id,discussion_id,library_id,reason,status,created_at) on public.hub_community_reports to authenticated;
drop policy if exists hub_regions_read on public.hub_regions;
create policy hub_regions_read on public.hub_regions for select to authenticated using(true);
drop policy if exists hub_regions_admin on public.hub_regions;
create policy hub_regions_admin on public.hub_regions for update to authenticated using(exists(select 1 from public.admins where id=auth.uid())) with check(exists(select 1 from public.admins where id=auth.uid()));
drop policy if exists hub_member_region_own on public.hub_member_regions;
create policy hub_member_region_own on public.hub_member_regions for all to authenticated using(user_id=auth.uid()) with check(user_id=auth.uid());
drop policy if exists hub_discussion_read on public.hub_discussions;
create policy hub_discussion_read on public.hub_discussions for select to authenticated using(status='approved' or author_id=auth.uid() or exists(select 1 from public.admins where id=auth.uid()));
drop policy if exists hub_discussion_insert on public.hub_discussions;
create policy hub_discussion_insert on public.hub_discussions for insert to authenticated with check(author_id=auth.uid() and status='pending');
-- Validate reply target in a trigger rather than recursive RLS.
create or replace function public.hub_reply_guard() returns trigger language plpgsql security definer set search_path='' as $$
begin
 if new.parent_id is not null and not exists(select 1 from public.hub_discussions where id=new.parent_id and parent_id is null and status='approved') then raise exception 'Reply target unavailable'; end if;
 return new;
end $$;
drop trigger if exists hub_reply_guard_trigger on public.hub_discussions;
create trigger hub_reply_guard_trigger before insert on public.hub_discussions for each row execute function public.hub_reply_guard();
drop policy if exists hub_library_read on public.hub_library;
create policy hub_library_read on public.hub_library for select to authenticated using(status='approved' or author_id=auth.uid() or exists(select 1 from public.admins where id=auth.uid()));
drop policy if exists hub_library_insert on public.hub_library;
create policy hub_library_insert on public.hub_library for insert to authenticated with check(author_id=auth.uid() and status='pending');
drop policy if exists hub_reports_read on public.hub_community_reports;
create policy hub_reports_read on public.hub_community_reports for select to authenticated using(reporter_id=auth.uid() or exists(select 1 from public.admins where id=auth.uid()));
drop policy if exists hub_reports_insert on public.hub_community_reports;
create policy hub_reports_insert on public.hub_community_reports for insert to authenticated with check(reporter_id=auth.uid() and status='open' and ((discussion_id is not null and exists(select 1 from public.hub_discussions d where d.id=discussion_id and d.status='approved')) or (library_id is not null and exists(select 1 from public.hub_library l where l.id=library_id and l.status='approved'))));
drop policy if exists hub_polls_read on public.hub_polls;
create policy hub_polls_read on public.hub_polls for select to authenticated using(true);
drop policy if exists hub_polls_insert on public.hub_polls;
create policy hub_polls_insert on public.hub_polls for insert to authenticated with check(exists(select 1 from public.admins where id=auth.uid()));
drop policy if exists hub_polls_update on public.hub_polls;
create policy hub_polls_update on public.hub_polls for update to authenticated using(exists(select 1 from public.admins where id=auth.uid())) with check(exists(select 1 from public.admins where id=auth.uid()));
drop policy if exists hub_votes_own on public.hub_poll_votes;
create policy hub_votes_own on public.hub_poll_votes for select to authenticated using(voter_id=auth.uid());
-- No direct vote insert; validate poll is open and choice exists under a row lock.
create or replace function public.hub_cast_vote(p_poll bigint,p_choice integer) returns void language plpgsql security definer set search_path='' as $$
declare p public.hub_polls%rowtype;
begin
 if auth.uid() is null or not public.hub_writes_allowed() then raise exception 'Voting unavailable' using errcode='42501'; end if;
 select * into p from public.hub_polls where id=p_poll for update;
 if not found or p.closed or p_choice is null or p_choice not between 1 and 4 or (p_choice=3 and btrim(p.option_c)='') or (p_choice=4 and btrim(p.option_d)='') then raise exception 'Invalid or closed poll'; end if;
 insert into public.hub_poll_votes(poll_id,voter_id,choice) values(p_poll,auth.uid(),p_choice);
end $$;
create or replace function public.hub_poll_results(p_poll bigint) returns table(choice integer,votes bigint) language sql stable security definer set search_path='' as $$
 select v.choice,count(*) from public.hub_poll_votes v where auth.uid() is not null and v.poll_id=p_poll and exists(select 1 from public.hub_polls p where p.id=p_poll and (p.closed or exists(select 1 from public.hub_poll_votes mine where mine.poll_id=p_poll and mine.voter_id=auth.uid()))) group by v.choice order by v.choice
$$;
create or replace function public.hub_directory() returns table(nickname text,bio text,region text) language sql stable security definer set search_path='' as $$
 select m.nickname,m.bio,m.region from public.hub_member_regions m where auth.uid() is not null and m.directory_visible order by m.nickname,m.user_id limit 200
$$;
-- Regional groups are self-selected; only aggregate counts, no member roster or inferred location.
create or replace function public.hub_regional_metrics() returns table(region text,members bigint,completed_days bigint) language plpgsql stable security definer set search_path='' as $$
begin
 if not exists(select 1 from public.admins where id=auth.uid()) then raise exception 'Administrator required' using errcode='42501'; end if;
 return query select m.region,count(*),case when count(*)>=3 then sum((select count(*) from public.progress p where p.user_id=m.user_id))::bigint else null end from public.hub_member_regions m group by m.region order by m.region;
end $$;
create or replace function public.hub_moderate_content(p_kind text,p_id bigint,p_status text) returns void language plpgsql security definer set search_path='' as $$
begin
 if not exists(select 1 from public.admins where id=auth.uid()) then raise exception 'Administrator required' using errcode='42501'; end if;
 if p_kind='report' and p_status='resolved' then update public.hub_community_reports set status='resolved' where id=p_id;
 elsif p_kind='discussion' and p_status in ('approved','rejected','hidden') then
  -- Serialize approval and hiding of threads/replies to prevent conflicting moderation decisions.
  lock table public.hub_discussions in share row exclusive mode;
  if p_status='approved' and exists(select 1 from public.hub_discussions d join public.hub_discussions parent on parent.id=d.parent_id where d.id=p_id and parent.status<>'approved') then raise exception 'Approve parent first'; end if;
  update public.hub_discussions set status=p_status where id=p_id;
  if p_status<>'approved' then update public.hub_discussions set status='hidden' where parent_id=p_id and status='approved'; end if;
 elsif p_kind='library' and p_status in ('approved','rejected','hidden') then update public.hub_library set status=p_status where id=p_id;
 else raise exception 'Invalid moderation action'; end if;
end $$;
revoke all on function public.hub_reply_guard(),public.hub_cast_vote(bigint,integer),public.hub_poll_results(bigint),public.hub_directory(),public.hub_regional_metrics(),public.hub_moderate_content(text,bigint,text) from public,anon,authenticated;
grant execute on function public.hub_cast_vote(bigint,integer),public.hub_poll_results(bigint),public.hub_directory(),public.hub_regional_metrics(),public.hub_moderate_content(text,bigint,text) to authenticated;
do $$
declare t text;
begin
 foreach t in array array['hub_regions','hub_member_regions','hub_discussions','hub_library','hub_community_reports','hub_polls'] loop
  execute format('drop policy if exists hub_maintenance_insert on public.%I',t);
  execute format('create policy hub_maintenance_insert on public.%I as restrictive for insert to authenticated with check(public.hub_writes_allowed())',t);
  execute format('drop policy if exists hub_maintenance_update on public.%I',t);
  execute format('create policy hub_maintenance_update on public.%I as restrictive for update to authenticated using(public.hub_writes_allowed()) with check(public.hub_writes_allowed())',t);
 end loop;
 foreach t in array array['hub_regions','hub_discussions','hub_library','hub_community_reports','hub_polls'] loop
  execute format('drop trigger if exists hub_admin_audit_trigger on public.%I',t);
  execute format('create trigger hub_admin_audit_trigger after insert or update or delete on public.%I for each row execute function public.hub_log_admin_action()',t);
 end loop;
end $$;
-- New features require renewed role-isolation and browser verification; public mode closes automatically.
update public.hub_launch_checklist set verified=false,note='Re-test Phase 18 community permissions and browser flows.',updated_at=now(),updated_by=null where item in ('role_isolation','browser');
update public.hub_launch_controls set registration_mode='closed' where id=1 and registration_mode='public';
create or replace function public.hub_system_health()
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare expected text[]:=array['admins','progress','tasks','submissions','hub_profiles','hub_referrals','hub_settings','hub_announcements','hub_reviews','hub_deletion_requests','hub_growth_daily','hub_mentor_requests','hub_events','hub_portfolio','hub_readiness','hub_content_plans','hub_feedback','hub_audit','hub_launch_controls','hub_launch_checklist','hub_regions','hub_member_regions','hub_discussions','hub_library','hub_community_reports','hub_polls','hub_poll_votes'];
begin
 if not exists(select 1 from public.admins where id=auth.uid()) then raise exception 'Administrator required' using errcode='42501'; end if;
 return jsonb_build_object('checked_at',now(),'tables_expected',cardinality(expected),
 'tables_with_rls',(select count(*) from pg_catalog.pg_class c join pg_catalog.pg_namespace n on n.oid=c.relnamespace where n.nspname='public' and c.relname=any(expected) and c.relkind='r' and c.relrowsecurity),
 'admins',(select count(*) from public.admins),'verified_items',(select count(*) from public.hub_launch_checklist where verified),
 'registration_mode',(select registration_mode from public.hub_launch_controls where id=1),'maintenance',(select maintenance from public.hub_launch_controls where id=1),
 'pending_deletion_requests',(select count(*) from public.hub_deletion_requests),'open_feedback',(select count(*) from public.hub_feedback where status='open'),'pending_mentorship',(select count(*) from public.hub_mentor_requests where status='pending'));
end $$;
create or replace function public.hub_log_admin_action()
returns trigger language plpgsql security definer set search_path='' as $$
declare actor uuid:=auth.uid(); row_data jsonb; k text;
begin
 if actor is not null and exists(select 1 from public.admins where id=actor) then
  if TG_OP='DELETE' then row_data=to_jsonb(OLD); else row_data=to_jsonb(NEW); end if;
  k=coalesce(row_data->>'id',row_data->>'submission_id',row_data->>'item',row_data->>'code','unknown');
  insert into public.hub_audit(actor_id,entity,operation,record_key) values(actor,TG_TABLE_NAME,TG_OP,k);
 end if;
 if TG_OP='DELETE' then return OLD; else return NEW; end if;
end $$;
commit;
