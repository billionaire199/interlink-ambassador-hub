-- Phase 9: run after schema.sql and phase8.sql, in Supabase SQL Editor.
begin;
create table if not exists public.hub_announcements (
 id bigint generated always as identity primary key,
 title text not null check(char_length(btrim(title)) between 1 and 120),
 body text not null check(char_length(btrim(body)) between 1 and 3000),
 created_at timestamptz not null default now()
);
create table if not exists public.hub_reviews (
 submission_id bigint primary key references public.submissions(id) on delete cascade,
 status text not null check(status in ('approved','rejected')),
 feedback text not null default '' check(char_length(feedback)<=1000),
 reviewed_at timestamptz not null default now(),
 reviewer_id uuid references auth.users(id) on delete set null
);
alter table public.hub_announcements enable row level security;
alter table public.hub_reviews enable row level security;
revoke all on public.hub_announcements,public.hub_reviews from public,anon,authenticated;
grant select,delete on public.hub_announcements to authenticated;
grant insert(title,body) on public.hub_announcements to authenticated;
grant usage on sequence public.hub_announcements_id_seq to authenticated;
grant select(submission_id,status,feedback,reviewed_at) on public.hub_reviews to authenticated;
drop policy if exists hub_ann_read on public.hub_announcements;
create policy hub_ann_read on public.hub_announcements for select to authenticated using(true);
drop policy if exists hub_ann_insert on public.hub_announcements;
create policy hub_ann_insert on public.hub_announcements for insert to authenticated with check(exists(select 1 from public.admins where id=auth.uid()));
drop policy if exists hub_ann_delete on public.hub_announcements;
create policy hub_ann_delete on public.hub_announcements for delete to authenticated using(exists(select 1 from public.admins where id=auth.uid()));
drop policy if exists hub_review_read on public.hub_reviews;
create policy hub_review_read on public.hub_reviews for select to authenticated using(exists(select 1 from public.submissions s where s.id=submission_id and (s.user_id=auth.uid() or exists(select 1 from public.admins where id=auth.uid()))));
create or replace function public.hub_review_submission(p_id bigint,p_status text,p_feedback text)
returns void language plpgsql security definer set search_path='' as $$
begin
 if not exists(select 1 from public.admins where id=auth.uid()) then raise exception 'Administrator required' using errcode='42501'; end if;
 if p_status not in ('approved','rejected') or p_status is null or p_feedback is null or char_length(p_feedback)>1000 then raise exception 'Invalid review'; end if;
 insert into public.hub_reviews(submission_id,status,feedback,reviewer_id)
 values(p_id,p_status,p_feedback,auth.uid())
 on conflict(submission_id) do update set status=excluded.status,feedback=excluded.feedback,reviewer_id=excluded.reviewer_id,reviewed_at=now();
end $$;
create or replace function public.hub_admin_metrics(p_start timestamptz,p_end timestamptz)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare result jsonb;
begin
 if not exists(select 1 from public.admins where id=auth.uid()) then raise exception 'Administrator required' using errcode='42501'; end if;
 if p_start is null or p_end is null or p_start>=p_end or p_end-p_start>interval '366 days' then raise exception 'Invalid reporting window'; end if;
 select jsonb_build_object(
 'registered_accounts',(select count(*) from auth.users),
 'confirmed_accounts',(select count(*) from auth.users where email_confirmed_at is not null),
 'new_accounts_period',(select count(*) from auth.users where created_at>=p_start and created_at<p_end),
 'learners_started',(select count(distinct user_id) from public.progress),
 'course_completed',(select count(*) from (select user_id from public.progress where lesson between 0 and 6 group by user_id having count(*)=7) x),
 'profiles',(select count(*) from public.hub_profiles),
 'leaderboard_opt_in',(select count(*) from public.hub_profiles where visible),
 'accepted_invites',(select count(*) from public.hub_referrals),
 'published_tasks',(select count(*) from public.tasks),
 'submissions_total',(select count(*) from public.submissions),
 'submissions_period',(select count(*) from public.submissions where created_at>=p_start and created_at<p_end),
 'approved_current',(select count(*) from public.hub_reviews where status='approved'),
 'rejected_current',(select count(*) from public.hub_reviews where status='rejected'),
 'pending_current',(select count(*) from public.submissions s where not exists(select 1 from public.hub_reviews r where r.submission_id=s.id)),
 'announcements_period',(select count(*) from public.hub_announcements where created_at>=p_start and created_at<p_end)
 ) into result;
 return result;
end $$;
revoke all on function public.hub_review_submission(bigint,text,text),public.hub_admin_metrics(timestamptz,timestamptz) from public,anon,authenticated;
grant execute on function public.hub_review_submission(bigint,text,text),public.hub_admin_metrics(timestamptz,timestamptz) to authenticated;
commit;
