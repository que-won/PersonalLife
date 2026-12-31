create table if not exists public.financial_accounts (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  name text not null check (char_length(trim(name)) between 1 and 100),
  account_type text not null check (
    account_type in ('cash', 'bank', 'mobile_money', 'savings', 'digital_wallet', 'other')
  ),
  currency text not null check (currency in ('USD', 'LRD')),
  opening_balance numeric(18, 2) not null default 0,
  notes text,
  is_archived boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (id, user_id, currency)
);

create table if not exists public.financial_transactions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  account_id uuid not null,
  destination_account_id uuid,
  transaction_type text not null check (transaction_type in ('income', 'expense', 'transfer')),
  title text not null check (char_length(trim(title)) between 1 and 160),
  category text,
  counterparty text,
  payment_method text,
  classification text check (
    classification is null or classification in ('essential', 'non_essential', 'emergency', 'personal', 'business', 'family_support')
  ),
  amount numeric(18, 2) not null check (amount > 0),
  currency text not null check (currency in ('USD', 'LRD')),
  reporting_currency text not null check (reporting_currency in ('USD', 'LRD')),
  exchange_rate numeric(20, 8) not null check (exchange_rate > 0),
  reporting_amount numeric(20, 2) generated always as (round(amount * exchange_rate, 2)) stored,
  transaction_date date not null default current_date,
  notes text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint financial_transactions_source_account_fk
    foreign key (account_id, user_id, currency)
    references public.financial_accounts (id, user_id, currency)
    on delete restrict,
  constraint financial_transactions_destination_account_fk
    foreign key (destination_account_id, user_id, currency)
    references public.financial_accounts (id, user_id, currency)
    on delete restrict,
  constraint financial_transactions_transfer_accounts_check check (
    (transaction_type = 'transfer' and destination_account_id is not null and destination_account_id <> account_id)
    or (transaction_type in ('income', 'expense') and destination_account_id is null)
  )
);

create index if not exists financial_accounts_user_active_idx
  on public.financial_accounts (user_id, is_archived, name);
create index if not exists financial_transactions_user_date_idx
  on public.financial_transactions (user_id, transaction_date desc, created_at desc);
create index if not exists financial_transactions_account_date_idx
  on public.financial_transactions (account_id, transaction_date desc);

drop trigger if exists set_financial_accounts_updated_at on public.financial_accounts;
create trigger set_financial_accounts_updated_at
before update on public.financial_accounts
for each row execute function public.set_updated_at();

drop trigger if exists set_financial_transactions_updated_at on public.financial_transactions;
create trigger set_financial_transactions_updated_at
before update on public.financial_transactions
for each row execute function public.set_updated_at();

alter table public.financial_accounts enable row level security;
alter table public.financial_transactions enable row level security;

drop policy if exists "Users manage their own financial accounts" on public.financial_accounts;
create policy "Users manage their own financial accounts"
on public.financial_accounts for all to authenticated
using ((select auth.uid()) = user_id)
with check ((select auth.uid()) = user_id);

drop policy if exists "Users manage their own financial transactions" on public.financial_transactions;
create policy "Users manage their own financial transactions"
on public.financial_transactions for all to authenticated
using ((select auth.uid()) = user_id)
with check ((select auth.uid()) = user_id);

grant select, insert, update on public.financial_accounts to authenticated;
grant select, insert, update, delete on public.financial_transactions to authenticated;

create or replace view public.financial_account_balances
with (security_invoker = true)
as
select
  account.id as account_id,
  account.user_id,
  account.name,
  account.account_type,
  account.currency,
  account.notes,
  account.opening_balance
    + coalesce(sum(
      case
          when entry.transaction_type = 'income' then entry.amount
          when entry.transaction_type = 'expense' then -entry.amount
          when entry.transaction_type = 'transfer'
            and entry.destination_account_id = account.id then entry.amount
          when entry.transaction_type = 'transfer'
            and entry.account_id = account.id then -entry.amount
        else 0
      end
    ), 0) as current_balance,
  account.is_archived
from public.financial_accounts as account
left join public.financial_transactions as entry
    on entry.user_id = account.user_id
  and (
      entry.account_id = account.id
      or entry.destination_account_id = account.id
  )
group by account.id, account.user_id, account.name, account.account_type,
  account.currency, account.notes, account.opening_balance, account.is_archived;

grant select on public.financial_account_balances to authenticated;

create or replace function public.get_financial_summary(p_start date, p_end date)
returns table (
  reporting_currency text,
  income numeric,
  expenses numeric,
  net_cash_flow numeric,
  transaction_count bigint
)
language sql
stable
security invoker
set search_path = public, pg_temp
as $$
  select
    entry.reporting_currency,
    coalesce(sum(entry.reporting_amount) filter (where entry.transaction_type = 'income'), 0),
    coalesce(sum(entry.reporting_amount) filter (where entry.transaction_type = 'expense'), 0),
    coalesce(sum(entry.reporting_amount) filter (where entry.transaction_type = 'income'), 0)
      - coalesce(sum(entry.reporting_amount) filter (where entry.transaction_type = 'expense'), 0),
    count(*)
  from public.financial_transactions as entry
  where entry.user_id = (select auth.uid())
    and entry.transaction_type in ('income', 'expense')
    and (p_start is null or entry.transaction_date >= p_start)
    and (p_end is null or entry.transaction_date <= p_end)
  group by entry.reporting_currency
  order by entry.reporting_currency;
$$;

revoke all on function public.get_financial_summary(date, date) from public, anon;
grant execute on function public.get_financial_summary(date, date) to authenticated;

drop trigger if exists audit_financial_account_changes on public.financial_accounts;
create trigger audit_financial_account_changes
after insert or update or delete on public.financial_accounts
for each row execute function public.audit_personal_record_changes();

drop trigger if exists audit_financial_transaction_changes on public.financial_transactions;
create trigger audit_financial_transaction_changes
after insert or update or delete on public.financial_transactions
for each row execute function public.audit_personal_record_changes();

notify pgrst, 'reload schema';
