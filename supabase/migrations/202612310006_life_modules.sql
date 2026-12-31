create table if not exists public.personal_life_entries (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  module text not null check (
    module in (
      'achievement', 'education', 'skill', 'career',
      'project', 'task', 'journal', 'relationship', 'health'
    )
  ),
  parent_id uuid,
  title text not null check (char_length(trim(title)) between 1 and 180),
  category text not null default 'General' check (char_length(trim(category)) between 1 and 100),
  details text,
  occurred_on date,
  start_date date,
  target_date date,
  priority text check (priority is null or priority in ('low', 'medium', 'high')),
  status text not null default 'active' check (
    status in ('planned', 'active', 'in_progress', 'completed', 'paused', 'archived')
  ),
  progress_percent smallint,
  mood smallint,
  tags text[] not null default '{}',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (id, user_id),
  constraint personal_life_entries_parent_owner_fk
    foreign key (parent_id, user_id)
    references public.personal_life_entries (id, user_id)
    on delete cascade,
  constraint personal_life_entries_parent_module_check
    check (module = 'task' or parent_id is null),
  constraint personal_life_entries_progress_check
    check (
      (module in ('education', 'skill', 'career', 'project', 'task')
        and progress_percent is not null
        and progress_percent between 0 and 100)
      or (module not in ('education', 'skill', 'career', 'project', 'task')
        and progress_percent is null)
    ),
  constraint personal_life_entries_mood_check
    check (
      mood is null
      or (module in ('journal', 'health') and mood between 1 and 5)
    ),
  constraint personal_life_entries_tag_count_check
    check (cardinality(tags) <= 30),
  constraint personal_life_entries_date_range_check
    check (start_date is null or target_date is null or target_date >= start_date),
  constraint personal_life_entries_completed_progress_check
    check (status <> 'completed' or progress_percent is null or progress_percent = 100)
);

create index if not exists personal_life_entries_user_module_created_idx
  on public.personal_life_entries (user_id, module, created_at desc);
create index if not exists personal_life_entries_parent_idx
  on public.personal_life_entries (parent_id)
  where parent_id is not null;

create or replace function public.validate_personal_life_entry_parent()
returns trigger
language plpgsql
security invoker
set search_path = public, pg_temp
as $$
declare
  parent_module text;
begin
  if new.module <> 'project' and exists (
    select 1
    from public.personal_life_entries
    where parent_id = new.id
      and user_id = new.user_id
      and module = 'task'
  ) then
    raise exception 'A project with tasks cannot be changed to another record type.';
  end if;

  if new.module = 'task' and new.parent_id is not null then
    select module into parent_module
    from public.personal_life_entries
    where id = new.parent_id and user_id = new.user_id;

    if not found or parent_module <> 'project' then
      raise exception 'A task can only belong to one of your projects.';
    end if;
  end if;

  return new;
end;
$$;

drop trigger if exists validate_personal_life_entry_parent on public.personal_life_entries;
create trigger validate_personal_life_entry_parent
before insert or update of module, parent_id, user_id on public.personal_life_entries
for each row execute function public.validate_personal_life_entry_parent();

drop trigger if exists set_personal_life_entries_updated_at on public.personal_life_entries;
create trigger set_personal_life_entries_updated_at
before update on public.personal_life_entries
for each row execute function public.set_updated_at();

alter table public.personal_life_entries enable row level security;

drop policy if exists "Users manage their own personal life entries" on public.personal_life_entries;
create policy "Users manage their own personal life entries"
on public.personal_life_entries for all to authenticated
using ((select auth.uid()) = user_id)
with check ((select auth.uid()) = user_id);

grant select, insert, update, delete on public.personal_life_entries to authenticated;

notify pgrst, 'reload schema';
