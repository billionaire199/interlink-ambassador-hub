-- Phase 15. Run after phase14.sql. No existing member data is reset.
begin;
create table if not exists public.hub_content_plans (
 id bigint generated always as identity primary key,
 user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
 due_date date not null,
 channel text not null check(channel in ('x','instagram','facebook','youtube','telegram','other')),
 title text not null check(char_length(btrim(title)) between 1 and 120),
 draft text not null default '' check(char_length(draft)<=2000),
 completed boolean not null default false,
 created_at timestamptz not null default now()
);
create index if not exists hub_plan_user_date on public.hub_content_plans(user_id,due_date);
create table if not exists public.hub_feedback (
 id bigint generated always as identity primary key,
 user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
 category text not null check(category in ('suggestion','issue','other')),
 message text not null check(char_length(btrim(message)) between 1 and 1500),
 status text not null default 'open' check(status in ('open','resolved')),
 reply text not null default '' check(char_length(reply)<=1000),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);
create table if not exists public.hub_audit (
 id bigint generated always as identity primary key,
 actor_id uuid references auth.users(id) on delete set null,
 entity text not null,
 operation text not null check(operation in ('INSERT','UPDATE','DELETE')),
 record_key text not null,
 occurred_at timestamptz not null default now()
);
alter table public.hub_content_plans enable row level security;
alter table public.hub_feedback enable row level security;
alter table public.hub_audit enable row level security;
revoke all on public.hub_content_plans,public.hub_feedback,public.hub_audit from public,anon,authenticated;
grant select,delete on public.hub_content_plans to authenticated;
grant insert(due_date,channel,title,draft),update(completed) on public.hub_content_plans to authenticated;
grant select on public.hub_feedback,public.hub_audit to authenticated;
grant insert(category,message) on public.hub_feedback to authenticated;
grant usage on sequence public.hub_content_plans_id_seq,public.hub_feedback_id_seq to authenticated;
drop policy if exists hub_plans_own on public.hub_content_plans;
create policy hub_plans_own on public.hub_content_plans for all to authenticated using(user_id=auth.uid()) with check(user_id=auth.uid());
drop policy if exists hub_feedback_read on public.hub_feedback;
create policy hub_feedback_read on public.hub_feedback for select to authenticated using(user_id=auth.uid() or exists(select 1 from public.admins where id=auth.uid()));
drop policy if exists hub_feedback_insert on public.hub_feedback;
create policy hub_feedback_insert on public.hub_feedback for insert to authenticated with check(user_id=auth.uid());
drop policy if exists hub_audit_read on public.hub_audit;
create policy hub_audit_read on public.hub_audit for select to authenticated using(exists(select 1 from public.admins where id=auth.uid()));
-- Existing date-based daily challenges become available automatically on the scheduled UTC date.
-- Batch creation is atomic and does not overwrite existing challenges.
create or replace function public.hub_schedule_challenges(p_start date,p_days integer)
returns integer language plpgsql security invoker set search_path='' as $$
declare inserted integer;
begin
 if not exists(select 1 from public.admins where id=auth.uid()) then raise exception 'Administrator required' using errcode='42501'; end if;
 if p_start is null or p_days is null or p_days not between 1 and 30 or p_start<(now() at time zone 'UTC')::date or p_start>(now() at time zone 'UTC')::date+365 then raise exception 'Choose today or a future UTC date within one year and 1–30 days'; end if;
 insert into public.tasks(title,description,challenge_date)
 select (array['Source verification','Welcome a newcomer','Original educational post','Community safety','Constructive discussion','Portfolio reflection','Application preparation'])[1+(i%7)],
 (array['Verify one project claim using an official source. Summarize it in your own words with a reference.','Draft a respectful welcome message and a helpful answer to a beginner question.','Create an original educational draft with a source. Do not make financial or selection promises.','Draft a reminder about protecting credentials and using official verification channels.','Prepare a useful discussion question and a thoughtful response. Avoid spam.','Record an honest contribution and what you learned from it.','Review the official application instructions and prepare a private checklist.'])[1+(i%7)], p_start+i
 from generate_series(0,p_days-1) as g(i)
 on conflict(challenge_date) where challenge_date is not null do nothing;
 get diagnostics inserted=row_count;
 return inserted;
end $$;
create or replace function public.hub_feedback_reply(p_id bigint,p_reply text,p_status text)
returns void language plpgsql security definer set search_path='' as $$
begin
 if not exists(select 1 from public.admins where id=auth.uid()) then raise exception 'Administrator required' using errcode='42501'; end if;
 if p_status is null or p_status not in ('open','resolved') or p_reply is null or char_length(btrim(p_reply)) not between 1 and 1000 then raise exception 'Invalid response'; end if;
 update public.hub_feedback set reply=p_reply,status=p_status,updated_at=now() where id=p_id;
 if not found then raise exception 'Feedback not found'; end if;
end $$;
-- Log only action metadata, not message bodies, secrets, or before/after payloads.
create or replace function public.hub_log_admin_action()
returns trigger language plpgsql security definer set search_path='' as $$
declare actor uuid:=auth.uid(); row_data jsonb; k text;
begin
 if actor is not null and exists(select 1 from public.admins where id=actor) then
  if TG_OP='DELETE' then row_data=to_jsonb(OLD); else row_data=to_jsonb(NEW); end if;
  k=coalesce(row_data->>'id',row_data->>'submission_id','unknown');
  insert into public.hub_audit(actor_id,entity,operation,record_key) values(actor,TG_TABLE_NAME,TG_OP,k);
 end if;
 if TG_OP='DELETE' then return OLD; else return NEW; end if;
end $$;
do $$
declare t text;
begin
 foreach t in array array['tasks','hub_announcements','hub_reviews','hub_events','hub_settings'] loop
  execute format('drop trigger if exists hub_admin_audit_trigger on public.%I',t);
  execute format('create trigger hub_admin_audit_trigger after insert or update or delete on public.%I for each row execute function public.hub_log_admin_action()',t);
 end loop;
 foreach t in array array['hub_mentor_requests','hub_feedback'] loop
  execute format('drop trigger if exists hub_admin_audit_trigger on public.%I',t);
  execute format('create trigger hub_admin_audit_trigger after update on public.%I for each row execute function public.hub_log_admin_action()',t);
 end loop;
end $$;
revoke all on function public.hub_schedule_challenges(date,integer),public.hub_feedback_reply(bigint,text,text),public.hub_log_admin_action() from public,anon,authenticated;
grant execute on function public.hub_schedule_challenges(date,integer),public.hub_feedback_reply(bigint,text,text) to authenticated;
commit;
