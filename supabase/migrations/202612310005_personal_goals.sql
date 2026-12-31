create table if not exists public.personal_goals (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  title text not null check (char_length(trim(title)) between 1 and 160),
  category text not null check (char_length(trim(category)) between 1 and 80),
  description text,
  target_date date,
  priority text not null default 'medium' check (priority in ('low', 'medium', 'high')),
  status text not null default 'active' check (status in ('active', 'paused', 'completed', 'archived')),
  progress_percent smallint not null default 0 check (progress_percent between 0 and 100),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint personal_goals_completed_progress_check
    check (status <> 'completed' or progress_percent = 100)
);

create index if not exists personal_goals_user_status_target_idx
  on public.personal_goals (user_id, status, target_date);

drop trigger if exists set_personal_goals_updated_at on public.personal_goals;
create trigger set_personal_goals_updated_at
before update on public.personal_goals
for each row execute function public.set_updated_at();

alter table public.personal_goals enable row level security;

drop policy if exists "Users manage their own personal goals" on public.personal_goals;
create policy "Users manage their own personal goals"
on public.personal_goals for all to authenticated
using ((select auth.uid()) = user_id)
with check ((select auth.uid()) = user_id);

grant select, insert, update, delete on public.personal_goals to authenticated;

drop trigger if exists audit_personal_goal_changes on public.personal_goals;
create trigger audit_personal_goal_changes
after insert or update or delete on public.personal_goals
for each row execute function public.audit_personal_record_changes();

notify pgrst, 'reload schema';
