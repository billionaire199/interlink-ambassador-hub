-- Run once after Phase 9. Requests are processed manually in Supabase Auth.
begin;
create table if not exists public.hub_deletion_requests (
 user_id uuid primary key references auth.users(id) on delete cascade default auth.uid(),
 requested_at timestamptz not null default now()
);
alter table public.hub_deletion_requests enable row level security;
revoke all on public.hub_deletion_requests from public,anon,authenticated;
grant select,delete on public.hub_deletion_requests to authenticated;
grant insert(user_id) on public.hub_deletion_requests to authenticated;
drop policy if exists hub_deletion_read on public.hub_deletion_requests;
create policy hub_deletion_read on public.hub_deletion_requests for select to authenticated
 using(user_id=auth.uid() or exists(select 1 from public.admins where id=auth.uid()));
drop policy if exists hub_deletion_create on public.hub_deletion_requests;
create policy hub_deletion_create on public.hub_deletion_requests for insert to authenticated
 with check(user_id=auth.uid());
drop policy if exists hub_deletion_cancel on public.hub_deletion_requests;
create policy hub_deletion_cancel on public.hub_deletion_requests for delete to authenticated
 using(user_id=auth.uid());
commit;
