-- Phase 12: run after phase11.sql. No destructive changes.
begin;
create table if not exists public.hub_growth_daily (
 day date not null, source text not null check(source in ('direct','x','instagram','facebook','telegram','youtube','invite','other')),
 visits bigint not null default 0 check(visits>=0), cta_clicks bigint not null default 0 check(cta_clicks>=0),
 primary key(day,source)
);
create table if not exists public.hub_mentor_requests (
 id bigint generated always as identity primary key,
 user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
 topic text not null check(topic in ('academy','content','community','application')),
 question text not null check(char_length(btrim(question)) between 1 and 1000),
 status text not null default 'pending' check(status in ('pending','answered','closed')),
 reply text not null default '' check(char_length(reply)<=2000),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);
create unique index if not exists hub_one_pending_mentor on public.hub_mentor_requests(user_id) where status='pending';
create table if not exists public.hub_events (
 id bigint generated always as identity primary key,
 title text not null check(char_length(btrim(title)) between 1 and 120),
 description text not null check(char_length(btrim(description)) between 1 and 1000),
 starts_at timestamptz not null, ends_at timestamptz not null,
 meeting_url text not null default '' check(char_length(meeting_url)<=500 and (meeting_url='' or meeting_url ~ '^https://(meet[.]google[.]com/|([A-Za-z0-9-]+[.])?zoom[.]us/|t[.]me/)[A-Za-z0-9_+?&=.%/-]+$')),
 cancelled boolean not null default false,
 check(ends_at>starts_at and ends_at-starts_at<=interval '24 hours')
);
alter table public.hub_growth_daily enable row level security;
alter table public.hub_mentor_requests enable row level security;
alter table public.hub_events enable row level security;
revoke all on public.hub_growth_daily,public.hub_mentor_requests,public.hub_events from public,anon,authenticated;
grant select on public.hub_mentor_requests,public.hub_events to authenticated;
grant insert(topic,question) on public.hub_mentor_requests to authenticated;
grant insert(title,description,starts_at,ends_at,meeting_url),update(cancelled) on public.hub_events to authenticated;
grant usage on sequence public.hub_mentor_requests_id_seq,public.hub_events_id_seq to authenticated;
drop policy if exists hub_mentor_read on public.hub_mentor_requests;
create policy hub_mentor_read on public.hub_mentor_requests for select to authenticated using(user_id=auth.uid() or exists(select 1 from public.admins where id=auth.uid()));
drop policy if exists hub_mentor_create on public.hub_mentor_requests;
create policy hub_mentor_create on public.hub_mentor_requests for insert to authenticated with check(user_id=auth.uid());
drop policy if exists hub_events_read on public.hub_events;
create policy hub_events_read on public.hub_events for select to authenticated using(true);
drop policy if exists hub_events_create on public.hub_events;
create policy hub_events_create on public.hub_events for insert to authenticated with check(exists(select 1 from public.admins where id=auth.uid()));
drop policy if exists hub_events_cancel on public.hub_events;
create policy hub_events_cancel on public.hub_events for update to authenticated using(exists(select 1 from public.admins where id=auth.uid())) with check(exists(select 1 from public.admins where id=auth.uid()));
create or replace function public.hub_growth_record(p_source text,p_event text)
returns void language plpgsql security definer set search_path='' as $$
begin
 if p_source is null or p_source not in ('direct','x','instagram','facebook','telegram','youtube','invite','other') or p_event is null or p_event not in ('visit','cta') then raise exception 'Invalid growth event'; end if;
 insert into public.hub_growth_daily(day,source,visits,cta_clicks)
 values((now() at time zone 'UTC')::date,p_source,(p_event='visit')::int,(p_event='cta')::int)
 on conflict(day,source) do update set visits=public.hub_growth_daily.visits+excluded.visits,cta_clicks=public.hub_growth_daily.cta_clicks+excluded.cta_clicks;
end $$;
create or replace function public.hub_growth_report(p_start date,p_end date)
returns table(source text,visits bigint,cta_clicks bigint,signups bigint,confirmed bigint)
language plpgsql stable security definer set search_path='' as $$
begin
 if not exists(select 1 from public.admins where id=auth.uid()) then raise exception 'Administrator required' using errcode='42501'; end if;
 if p_start is null or p_end is null or p_end<=p_start or p_end-p_start>366 then raise exception 'Invalid reporting window'; end if;
 return query with channels(s) as (values ('direct'),('x'),('instagram'),('facebook'),('telegram'),('youtube'),('invite'),('other')),
 traffic as (select g.source,sum(g.visits)::bigint v,sum(g.cta_clicks)::bigint c from public.hub_growth_daily g where g.day>=p_start and g.day<p_end group by g.source),
 signup as (select u.raw_user_meta_data->>'hub_growth_source' s,count(*) n,count(*) filter(where u.email_confirmed_at is not null) ok from auth.users u where u.created_at>=(p_start::timestamp at time zone 'UTC') and u.created_at<(p_end::timestamp at time zone 'UTC') and u.raw_user_meta_data->>'hub_growth_consent'='true' group by 1)
 select ch.s,coalesce(t.v,0),coalesce(t.c,0),coalesce(a.n,0),coalesce(a.ok,0) from channels ch left join traffic t on t.source=ch.s left join signup a on a.s=ch.s;
end $$;
create or replace function public.hub_mentor_reply(p_id bigint,p_reply text,p_status text)
returns void language plpgsql security definer set search_path='' as $$
begin
 if not exists(select 1 from public.admins where id=auth.uid()) then raise exception 'Administrator required' using errcode='42501'; end if;
 if p_status is null or p_status not in ('answered','closed') or p_reply is null or char_length(btrim(p_reply)) not between 1 and 2000 then raise exception 'Invalid mentor reply'; end if;
 update public.hub_mentor_requests set reply=p_reply,status=p_status,updated_at=now() where id=p_id;
 if not found then raise exception 'Request not found'; end if;
end $$;
revoke all on function public.hub_growth_record(text,text),public.hub_growth_report(date,date),public.hub_mentor_reply(bigint,text,text) from public,anon,authenticated;
grant execute on function public.hub_growth_record(text,text) to anon,authenticated;
grant execute on function public.hub_growth_report(date,date),public.hub_mentor_reply(bigint,text,text) to authenticated;
commit;
