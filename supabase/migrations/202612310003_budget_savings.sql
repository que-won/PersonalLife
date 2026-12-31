create table if not exists public.budgets (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  name text not null check (char_length(trim(name)) between 1 and 100),
  category text not null check (char_length(trim(category)) between 1 and 100),
  period_type text not null check (period_type in ('daily', 'weekly', 'monthly', 'annual')),
  amount numeric(18, 2) not null check (amount > 0),
  currency text not null check (currency in ('USD', 'LRD')),
  starts_on date not null default current_date,
  ends_on date,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint budgets_date_range_check check (ends_on is null or ends_on >= starts_on)
);

create table if not exists public.savings_goals (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  account_id uuid not null,
  title text not null check (char_length(trim(title)) between 1 and 120),
  category text not null check (char_length(trim(category)) between 1 and 80),
  description text,
  target_amount numeric(18, 2) not null check (target_amount > 0),
  currency text not null check (currency in ('USD', 'LRD')),
  target_date date,
  status text not null default 'active' check (status in ('active', 'completed', 'paused')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint savings_goals_account_owner_currency_fk
    foreign key (account_id, user_id, currency)
    references public.financial_accounts (id, user_id, currency)
    on delete restrict,
  constraint savings_goals_one_per_account unique (account_id)
);

create index if not exists budgets_user_active_idx
  on public.budgets (user_id, is_active, period_type);
create index if not exists savings_goals_user_status_idx
  on public.savings_goals (user_id, status, target_date);

drop trigger if exists set_budgets_updated_at on public.budgets;
create trigger set_budgets_updated_at
before update on public.budgets
for each row execute function public.set_updated_at();

drop trigger if exists set_savings_goals_updated_at on public.savings_goals;
create trigger set_savings_goals_updated_at
before update on public.savings_goals
for each row execute function public.set_updated_at();

alter table public.budgets enable row level security;
alter table public.savings_goals enable row level security;

drop policy if exists "Users manage their own budgets" on public.budgets;
create policy "Users manage their own budgets"
on public.budgets for all to authenticated
using ((select auth.uid()) = user_id)
with check ((select auth.uid()) = user_id);

drop policy if exists "Users manage their own savings goals" on public.savings_goals;
create policy "Users manage their own savings goals"
on public.savings_goals for all to authenticated
using ((select auth.uid()) = user_id)
with check ((select auth.uid()) = user_id);

grant select, insert, update, delete on public.budgets to authenticated;
grant select, insert, update, delete on public.savings_goals to authenticated;

create or replace view public.budget_spending
with (security_invoker = true)
as
with budget_cycles as (
  select
    budget.*,
    case budget.period_type
      when 'daily' then current_date
      when 'weekly' then date_trunc('week', current_date)::date
      when 'monthly' then date_trunc('month', current_date)::date
      when 'annual' then date_trunc('year', current_date)::date
    end as cycle_start,
    case budget.period_type
      when 'daily' then current_date
      when 'weekly' then (date_trunc('week', current_date)::date + 6)
      when 'monthly' then ((date_trunc('month', current_date) + interval '1 month' - interval '1 day')::date)
      when 'annual' then ((date_trunc('year', current_date) + interval '1 year' - interval '1 day')::date)
    end as cycle_end
  from public.budgets as budget
)
select
  budget.id,
  budget.user_id,
  budget.name,
  budget.category,
  budget.period_type,
  budget.amount,
  budget.currency,
  budget.starts_on,
  budget.ends_on,
  budget.is_active,
  budget.cycle_start,
  budget.cycle_end,
  coalesce(sum(entry.amount), 0) as actual_spending,
  budget.amount - coalesce(sum(entry.amount), 0) as remaining_amount,
  least(100, coalesce(sum(entry.amount), 0) * 100 / budget.amount) as percentage_used
from budget_cycles as budget
left join public.financial_transactions as entry
  on entry.user_id = budget.user_id
  and entry.transaction_type = 'expense'
  and entry.currency = budget.currency
  and entry.category = budget.category
  and entry.transaction_date >= greatest(budget.cycle_start, budget.starts_on)
  and entry.transaction_date <= least(budget.cycle_end, coalesce(budget.ends_on, budget.cycle_end))
  and budget.starts_on <= budget.cycle_end
  and (budget.ends_on is null or budget.ends_on >= budget.cycle_start)
group by budget.id, budget.user_id, budget.name, budget.category, budget.period_type,
  budget.amount, budget.currency, budget.starts_on, budget.ends_on, budget.is_active,
  budget.cycle_start, budget.cycle_end;

grant select on public.budget_spending to authenticated;

create or replace view public.savings_goal_progress
with (security_invoker = true)
as
select
  goal.id,
  goal.user_id,
  goal.account_id,
  goal.title,
  goal.category,
  goal.description,
  goal.target_amount,
  goal.currency,
  goal.target_date,
  goal.status,
  greatest(coalesce(account.current_balance, 0), 0) as current_amount,
  least(
    100,
    greatest(coalesce(account.current_balance, 0), 0) * 100 / goal.target_amount
  ) as percentage_complete,
  account.name as account_name
from public.savings_goals as goal
left join public.financial_account_balances as account
  on account.account_id = goal.account_id
  and account.user_id = goal.user_id;

grant select on public.savings_goal_progress to authenticated;

drop trigger if exists audit_budget_changes on public.budgets;
create trigger audit_budget_changes
after insert or update or delete on public.budgets
for each row execute function public.audit_personal_record_changes();

drop trigger if exists audit_savings_goal_changes on public.savings_goals;
create trigger audit_savings_goal_changes
after insert or update or delete on public.savings_goals
for each row execute function public.audit_personal_record_changes();

notify pgrst, 'reload schema';
