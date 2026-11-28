-- Phase 8: run once in Supabase SQL Editor before enabling community features.
begin;
create table if not exists public.hub_profiles (
 user_id uuid primary key references auth.users(id) on delete cascade default auth.uid(),
 display_name text not null check(char_length(btrim(display_name)) between 2 and 40),
 bio text not null default '' check(char_length(bio)<=200),
 visible boolean not null default false,
 invite_code uuid not null unique default gen_random_uuid()
);
create table if not exists public.hub_referrals (
 invited_user uuid primary key references auth.users(id) on delete cascade,
 inviter uuid not null references auth.users(id) on delete cascade,
 check(invited_user<>inviter)
);
create table if not exists public.hub_settings (
 id int primary key check(id=1),
 telegram_url text not null default '' check(telegram_url='' or telegram_url ~ '^https://t[.]me/([A-Za-z0-9_]{5,}|[+][A-Za-z0-9_-]+)$')
);
insert into public.hub_settings(id) values(1) on conflict do nothing;
alter table public.hub_profiles enable row level security;
alter table public.hub_referrals enable row level security;
alter table public.hub_settings enable row level security;
revoke all on public.hub_profiles,public.hub_referrals,public.hub_settings from public,anon,authenticated;
grant select on public.hub_profiles to authenticated;
grant insert(display_name,bio,visible) on public.hub_profiles to authenticated;
grant update(display_name,bio,visible) on public.hub_profiles to authenticated;
grant select on public.hub_settings to authenticated;
grant update(telegram_url) on public.hub_settings to authenticated;
drop policy if exists hub_profile_read on public.hub_profiles;
create policy hub_profile_read on public.hub_profiles for select to authenticated using(user_id=auth.uid());
drop policy if exists hub_profile_insert on public.hub_profiles;
create policy hub_profile_insert on public.hub_profiles for insert to authenticated with check(user_id=auth.uid());
drop policy if exists hub_profile_update on public.hub_profiles;
create policy hub_profile_update on public.hub_profiles for update to authenticated using(user_id=auth.uid()) with check(user_id=auth.uid());
drop policy if exists hub_settings_read on public.hub_settings;
create policy hub_settings_read on public.hub_settings for select to authenticated using(true);
drop policy if exists hub_settings_admin on public.hub_settings;
create policy hub_settings_admin on public.hub_settings for update to authenticated using(exists(select 1 from public.admins where id=auth.uid())) with check(exists(select 1 from public.admins where id=auth.uid()));
create or replace function public.hub_leaderboard()
returns table(display_name text,bio text,completed bigint)
language sql stable security definer set search_path='' as $$
 select p.display_name,p.bio,count(pr.lesson) filter(where pr.lesson between 0 and 6) as completed
 from public.hub_profiles p left join public.progress pr on pr.user_id=p.user_id
 where p.visible and auth.uid() is not null
 group by p.user_id,p.display_name,p.bio
 order by completed desc,p.display_name,p.user_id limit 100
$$;
create or replace function public.hub_claim_invite(code uuid)
returns boolean language plpgsql security definer set search_path='' as $$
declare target uuid; affected int;
begin
 if auth.uid() is null then return false; end if;
 select p.user_id into target from public.hub_profiles p where p.invite_code=code;
 if target is null or target=auth.uid() then return false; end if;
 insert into public.hub_referrals(invited_user,inviter) values(auth.uid(),target) on conflict(invited_user) do nothing;
 get diagnostics affected=row_count;
 return affected=1;
end $$;
create or replace function public.hub_referral_count()
returns bigint language sql stable security definer set search_path='' as $$
 select count(*) from public.hub_referrals where inviter=auth.uid()
$$;
revoke all on function public.hub_leaderboard(),public.hub_claim_invite(uuid),public.hub_referral_count() from public,anon,authenticated;
grant execute on function public.hub_leaderboard(),public.hub_claim_invite(uuid),public.hub_referral_count() to authenticated;
commit;
