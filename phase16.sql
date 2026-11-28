-- Phase 16: launch controls default to closed registration, maintenance off.
-- Enable the Before User Created hook separately in Supabase Auth after this migration.
begin;
create table if not exists public.hub_launch_controls (
 id integer primary key check(id=1),
 registration_mode text not null default 'closed' check(registration_mode in ('closed','test','public')),
 maintenance boolean not null default false,
 notice text not null default '' check(char_length(notice)<=300),
 updated_at timestamptz not null default now()
);
insert into public.hub_launch_controls(id) values(1) on conflict do nothing;
alter table public.hub_launch_controls enable row level security;
revoke all on public.hub_launch_controls from public,anon,authenticated;
grant select on public.hub_launch_controls to anon,authenticated,supabase_auth_admin;
grant update(registration_mode,maintenance,notice) on public.hub_launch_controls to authenticated;
drop policy if exists hub_launch_read on public.hub_launch_controls;
create policy hub_launch_read on public.hub_launch_controls for select to anon,authenticated,supabase_auth_admin using(id=1);
drop policy if exists hub_launch_update on public.hub_launch_controls;
create policy hub_launch_update on public.hub_launch_controls for update to authenticated using(id=1 and exists(select 1 from public.admins where id=auth.uid())) with check(id=1 and exists(select 1 from public.admins where id=auth.uid()));
-- Supported Supabase Before User Created hook. Merely creating it does not activate it.
create or replace function public.hub_before_user_created(event jsonb)
returns jsonb language plpgsql stable security invoker set search_path='' as $$
declare state public.hub_launch_controls%rowtype;
begin
 select * into state from public.hub_launch_controls where id=1;
 if not found or state.maintenance or state.registration_mode='closed' then
  return jsonb_build_object('error',jsonb_build_object('http_code',403,'message','Hub registration is currently closed.'));
 end if;
 return '{}'::jsonb;
end $$;
revoke all on function public.hub_before_user_created(jsonb) from public,anon,authenticated;
grant usage on schema public to supabase_auth_admin;
grant execute on function public.hub_before_user_created(jsonb) to supabase_auth_admin;
-- Restrictive policies add maintenance write gates without changing existing read/ownership policies.
create or replace function public.hub_writes_allowed()
returns boolean language sql stable security invoker set search_path='' as $$
 select coalesce((select not maintenance from public.hub_launch_controls where id=1),false)
 or exists(select 1 from public.admins where id=auth.uid())
$$;
revoke all on function public.hub_writes_allowed() from public,anon,authenticated;
grant execute on function public.hub_writes_allowed() to authenticated;
do $$
declare t text;
begin
 foreach t in array array['progress','tasks','submissions','hub_profiles','hub_settings','hub_announcements','hub_events','hub_mentor_requests','hub_portfolio','hub_readiness','hub_content_plans','hub_feedback'] loop
  execute format('drop policy if exists hub_maintenance_insert on public.%I',t);
  execute format('create policy hub_maintenance_insert on public.%I as restrictive for insert to authenticated with check(public.hub_writes_allowed())',t);
  execute format('drop policy if exists hub_maintenance_update on public.%I',t);
  execute format('create policy hub_maintenance_update on public.%I as restrictive for update to authenticated using(public.hub_writes_allowed()) with check(public.hub_writes_allowed())',t);
  execute format('drop policy if exists hub_maintenance_delete on public.%I',t);
  execute format('create policy hub_maintenance_delete on public.%I as restrictive for delete to authenticated using(public.hub_writes_allowed())',t);
 end loop;
end $$;
-- SECURITY DEFINER write RPCs need explicit maintenance checks because they bypass RLS.
create or replace function public.hub_claim_invite(code uuid)
returns boolean language plpgsql security definer set search_path='' as $$
declare target uuid; affected int;
begin
 if auth.uid() is null or not public.hub_writes_allowed() then return false; end if;
 select p.user_id into target from public.hub_profiles p where p.invite_code=code;
 if target is null or target=auth.uid() then return false; end if;
 insert into public.hub_referrals(invited_user,inviter) values(auth.uid(),target) on conflict(invited_user) do nothing;
 get diagnostics affected=row_count;
 return affected=1;
end $$;
-- Anonymous counters remain intentionally approximate; suspend recording during maintenance.
create or replace function public.hub_growth_record(p_source text,p_event text)
returns void language plpgsql security definer set search_path='' as $$
begin
 if not coalesce((select not maintenance from public.hub_launch_controls where id=1),false) then return; end if;
 if p_source is null or p_source not in ('direct','x','instagram','facebook','telegram','youtube','invite','other') or p_event is null or p_event not in ('visit','cta') then raise exception 'Invalid growth event'; end if;
 insert into public.hub_growth_daily(day,source,visits,cta_clicks)
 values((now() at time zone 'UTC')::date,p_source,(p_event='visit')::int,(p_event='cta')::int)
 on conflict(day,source) do update set visits=public.hub_growth_daily.visits+excluded.visits,cta_clicks=public.hub_growth_daily.cta_clicks+excluded.cta_clicks;
end $$;
revoke all on function public.hub_claim_invite(uuid),public.hub_growth_record(text,text) from public,anon,authenticated;
grant execute on function public.hub_claim_invite(uuid) to authenticated;
grant execute on function public.hub_growth_record(text,text) to anon,authenticated;
-- Tighten legacy broad column grants; existing application uses explicit owned records.
revoke insert on public.submissions from authenticated;
grant insert(task_id,body) on public.submissions to authenticated;
revoke insert on public.tasks from authenticated;
grant insert(title,description,challenge_date) on public.tasks to authenticated;
revoke all on public.admins,public.progress,public.tasks,public.submissions from public,anon;
create index if not exists hub_submissions_user_created on public.submissions(user_id,created_at);
create index if not exists hub_portfolio_user_activity on public.hub_portfolio(user_id,activity_date);
create index if not exists hub_mentor_user_id on public.hub_mentor_requests(user_id,id);
create index if not exists hub_feedback_user_id on public.hub_feedback(user_id,id);
create index if not exists hub_events_starts on public.hub_events(starts_at);
create index if not exists hub_announcements_created on public.hub_announcements(created_at);
drop trigger if exists hub_admin_audit_trigger on public.hub_launch_controls;
create trigger hub_admin_audit_trigger after update on public.hub_launch_controls for each row execute function public.hub_log_admin_action();
commit;
