-- Phase 17: centralized launch checklist and read-only administrator health snapshot.
begin;
create table if not exists public.hub_launch_checklist (
 item text primary key check(item in ('auth_hook','captcha','email','role_isolation','recovery','browser','performance','backup_restore','privacy','branding')),
 verified boolean not null default false,
 note text not null default '' check(char_length(note)<=300),
 updated_at timestamptz not null default now(),
 updated_by uuid references auth.users(id) on delete set null
);
insert into public.hub_launch_checklist(item) values ('auth_hook'),('captcha'),('email'),('role_isolation'),('recovery'),('browser'),('performance'),('backup_restore'),('privacy'),('branding') on conflict do nothing;
alter table public.hub_launch_checklist enable row level security;
revoke all on public.hub_launch_checklist from public,anon,authenticated;
grant select on public.hub_launch_checklist to authenticated;
drop policy if exists hub_checklist_admin on public.hub_launch_checklist;
create policy hub_checklist_admin on public.hub_launch_checklist for select to authenticated using(exists(select 1 from public.admins where id=auth.uid()));
create or replace function public.hub_set_launch_check(p_item text,p_verified boolean,p_note text)
returns void language plpgsql security definer set search_path='' as $$
begin
 if not exists(select 1 from public.admins where id=auth.uid()) then raise exception 'Administrator required' using errcode='42501'; end if;
 if p_verified is null or p_note is null or char_length(p_note)>300 or (p_verified and char_length(btrim(p_note))=0) then raise exception 'Add a short evidence note'; end if;
 -- Serialize checklist changes with concurrent registration-mode updates.
 perform 1 from public.hub_launch_controls where id=1 for update;
 update public.hub_launch_checklist set verified=p_verified,note=btrim(p_note),updated_at=now(),updated_by=auth.uid() where item=p_item;
 if not found then raise exception 'Unknown checklist item'; end if;
 -- Revoking a verification closes public registration, but never changes existing accounts.
 if not p_verified then update public.hub_launch_controls set registration_mode='closed' where id=1 and registration_mode='public'; end if;
end $$;
create or replace function public.hub_public_launch_guard()
returns trigger language plpgsql security definer set search_path='' as $$
begin
 if NEW.registration_mode='public' and (select count(*) from public.hub_launch_checklist where verified)<>10 then raise exception 'Complete all launch checklist items before enabling public registration' using errcode='42501'; end if;
 NEW.updated_at=now();return NEW;
end $$;
drop trigger if exists hub_public_launch_guard_trigger on public.hub_launch_controls;
create trigger hub_public_launch_guard_trigger before update on public.hub_launch_controls for each row execute function public.hub_public_launch_guard();
-- If previously public, close until the new checklist is completed.
update public.hub_launch_controls set registration_mode='closed' where id=1 and registration_mode='public' and (select count(*) from public.hub_launch_checklist where verified)<>10;
create or replace function public.hub_system_health()
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare expected text[]:=array['admins','progress','tasks','submissions','hub_profiles','hub_referrals','hub_settings','hub_announcements','hub_reviews','hub_deletion_requests','hub_growth_daily','hub_mentor_requests','hub_events','hub_portfolio','hub_readiness','hub_content_plans','hub_feedback','hub_audit','hub_launch_controls','hub_launch_checklist'];
begin
 if not exists(select 1 from public.admins where id=auth.uid()) then raise exception 'Administrator required' using errcode='42501'; end if;
 return jsonb_build_object('checked_at',now(),'tables_expected',cardinality(expected),
 'tables_with_rls',(select count(*) from pg_catalog.pg_class c join pg_catalog.pg_namespace n on n.oid=c.relnamespace where n.nspname='public' and c.relname=any(expected) and c.relkind='r' and c.relrowsecurity),
 'admins',(select count(*) from public.admins),'verified_items',(select count(*) from public.hub_launch_checklist where verified),
 'registration_mode',(select registration_mode from public.hub_launch_controls where id=1),'maintenance',(select maintenance from public.hub_launch_controls where id=1),
 'pending_deletion_requests',(select count(*) from public.hub_deletion_requests),'open_feedback',(select count(*) from public.hub_feedback where status='open'),'pending_mentorship',(select count(*) from public.hub_mentor_requests where status='pending'));
end $$;
revoke all on function public.hub_set_launch_check(text,boolean,text),public.hub_public_launch_guard(),public.hub_system_health() from public,anon,authenticated;
grant execute on function public.hub_set_launch_check(text,boolean,text),public.hub_system_health() to authenticated;
-- Checklist updates are auditable; the existing metadata logger uses 'id' or 'submission_id', so add a specific item key.
create or replace function public.hub_log_admin_action()
returns trigger language plpgsql security definer set search_path='' as $$
declare actor uuid:=auth.uid(); row_data jsonb; k text;
begin
 if actor is not null and exists(select 1 from public.admins where id=actor) then
  if TG_OP='DELETE' then row_data=to_jsonb(OLD); else row_data=to_jsonb(NEW); end if;
  k=coalesce(row_data->>'id',row_data->>'submission_id',row_data->>'item','unknown');
  insert into public.hub_audit(actor_id,entity,operation,record_key) values(actor,TG_TABLE_NAME,TG_OP,k);
 end if;
 if TG_OP='DELETE' then return OLD; else return NEW; end if;
end $$;
drop trigger if exists hub_admin_audit_trigger on public.hub_launch_checklist;
create trigger hub_admin_audit_trigger after update on public.hub_launch_checklist for each row execute function public.hub_log_admin_action();
commit;
