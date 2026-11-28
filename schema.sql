-- Run once in a new Supabase project.
create table public.admins (id uuid primary key references auth.users on delete cascade);
create table public.progress (user_id uuid references auth.users on delete cascade default auth.uid(), lesson int check (lesson between 0 and 6), primary key(user_id,lesson));
create table public.tasks (id bigint generated always as identity primary key, title text not null check(char_length(title) between 1 and 100), description text not null check(char_length(description) between 1 and 500));
create table public.submissions (id bigint generated always as identity primary key, user_id uuid not null references auth.users on delete cascade default auth.uid(), task_id bigint not null references public.tasks, body text not null check(char_length(body) between 1 and 2000), created_at timestamptz default now(), unique(user_id,task_id));
alter table public.admins enable row level security;
alter table public.progress enable row level security;
alter table public.tasks enable row level security;
alter table public.submissions enable row level security;
create policy admin_self on public.admins for select to authenticated using(id=auth.uid());
create policy progress_self on public.progress for all to authenticated using(user_id=auth.uid()) with check(user_id=auth.uid());
create policy tasks_read on public.tasks for select to authenticated using(true);
create policy tasks_publish on public.tasks for insert to authenticated with check(exists(select 1 from public.admins where id=auth.uid()));
create policy submissions_read on public.submissions for select to authenticated using(user_id=auth.uid() or exists(select 1 from public.admins where id=auth.uid()));
create policy submissions_insert on public.submissions for insert to authenticated with check(user_id=auth.uid());
revoke all on public.admins,public.progress,public.tasks,public.submissions from anon,authenticated;
grant select on public.admins to authenticated;
grant select,insert,delete on public.progress to authenticated;
grant select,insert on public.tasks,public.submissions to authenticated;
grant usage,select on sequence public.tasks_id_seq,public.submissions_id_seq to authenticated;
insert into public.tasks(title,description) values ('Introduce yourself','Write a short community introduction.'),('Educational post','Share an original educational post.');
-- After administrator registers, run with their verified UUID:
-- insert into public.admins(id) values ('YOUR-USER-UUID');
