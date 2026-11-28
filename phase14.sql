-- Phase 14: run after Phase 12. Existing progress and submissions are preserved.
begin;
alter table public.tasks add column if not exists challenge_date date;
create unique index if not exists hub_daily_task_date on public.tasks(challenge_date) where challenge_date is not null;
-- Regular tasks remain open; daily challenges only accept submissions on their UTC date.
drop policy if exists submissions_insert on public.submissions;
create policy submissions_insert on public.submissions for insert to authenticated
 with check(user_id=auth.uid() and exists(select 1 from public.tasks t where t.id=task_id and (t.challenge_date is null or t.challenge_date=(now() at time zone 'UTC')::date)));
create table if not exists public.hub_portfolio (
 id bigint generated always as identity primary key,
 user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
 activity_date date not null,
 category text not null check(category in ('post','video','community','education','other')),
 title text not null check(char_length(btrim(title)) between 1 and 120),
 reference_url text not null default '' check(char_length(reference_url)<=500 and (reference_url='' or reference_url ~ '^https://[^[:space:]]+$')),
 reflection text not null default '' check(char_length(reflection)<=1000),
 created_at timestamptz not null default now()
);
create table if not exists public.hub_readiness (
 user_id uuid primary key default auth.uid() references auth.users(id) on delete cascade,
 official_requirements boolean not null default false,
 learning_review boolean not null default false,
 portfolio_review boolean not null default false,
 privacy_review boolean not null default false,
 application_plan boolean not null default false,
 next_steps text not null default '' check(char_length(next_steps)<=1000)
);
alter table public.hub_portfolio enable row level security;
alter table public.hub_readiness enable row level security;
revoke all on public.hub_portfolio,public.hub_readiness from public,anon,authenticated;
grant select,delete on public.hub_portfolio,public.hub_readiness to authenticated;
grant insert(activity_date,category,title,reference_url,reflection),update(activity_date,category,title,reference_url,reflection) on public.hub_portfolio to authenticated;
grant insert(official_requirements,learning_review,portfolio_review,privacy_review,application_plan,next_steps),update(official_requirements,learning_review,portfolio_review,privacy_review,application_plan,next_steps) on public.hub_readiness to authenticated;
grant usage on sequence public.hub_portfolio_id_seq to authenticated;
drop policy if exists hub_portfolio_own on public.hub_portfolio;
create policy hub_portfolio_own on public.hub_portfolio for all to authenticated using(user_id=auth.uid()) with check(user_id=auth.uid());
drop policy if exists hub_readiness_own on public.hub_readiness;
create policy hub_readiness_own on public.hub_readiness for all to authenticated using(user_id=auth.uid()) with check(user_id=auth.uid());
create or replace function public.hub_member_report(p_start date,p_end date)
returns jsonb language sql stable security invoker set search_path='' as $$
select jsonb_build_object(
 'portfolio_entries',(select count(*) from public.hub_portfolio where user_id=auth.uid() and activity_date>=p_start and activity_date<p_end),
 'posts',(select count(*) from public.hub_portfolio where user_id=auth.uid() and category='post' and activity_date>=p_start and activity_date<p_end),
 'videos',(select count(*) from public.hub_portfolio where user_id=auth.uid() and category='video' and activity_date>=p_start and activity_date<p_end),
 'community',(select count(*) from public.hub_portfolio where user_id=auth.uid() and category='community' and activity_date>=p_start and activity_date<p_end),
 'education',(select count(*) from public.hub_portfolio where user_id=auth.uid() and category='education' and activity_date>=p_start and activity_date<p_end),
 'other',(select count(*) from public.hub_portfolio where user_id=auth.uid() and category='other' and activity_date>=p_start and activity_date<p_end),
 'submissions',(select count(*) from public.submissions where user_id=auth.uid() and created_at>=(p_start::timestamp at time zone 'UTC') and created_at<(p_end::timestamp at time zone 'UTC')),
 'daily_submissions',(select count(*) from public.submissions s join public.tasks t on t.id=s.task_id where s.user_id=auth.uid() and t.challenge_date>=p_start and t.challenge_date<p_end),
 'approved_now',(select count(*) from public.submissions s join public.hub_reviews r on r.submission_id=s.id where s.user_id=auth.uid() and r.status='approved' and s.created_at>=(p_start::timestamp at time zone 'UTC') and s.created_at<(p_end::timestamp at time zone 'UTC')),
 'completed_days_now',(select count(*) from public.progress where user_id=auth.uid() and lesson between 0 and 6)
) where auth.uid() is not null and p_end>p_start and p_end-p_start<=366
$$;
revoke all on function public.hub_member_report(date,date) from public,anon,authenticated;
grant execute on function public.hub_member_report(date,date) to authenticated;
commit;
