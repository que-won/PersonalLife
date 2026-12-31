create table if not exists public.financial_obligations (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  direction text not null check (direction in ('payable', 'receivable')),
  title text not null check (char_length(trim(title)) between 1 and 160),
  counterparty text not null check (char_length(trim(counterparty)) between 1 and 160),
  currency text not null check (currency in ('USD', 'LRD')),
  principal numeric(18, 2) not null check (principal > 0),
  interest_rate numeric(7, 4) not null default 0 check (interest_rate >= 0),
  opened_on date not null default current_date,
  due_date date,
  notes text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (id, user_id, currency)
);

create table if not exists public.subscriptions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  title text not null check (char_length(trim(title)) between 1 and 160),
  vendor text not null check (char_length(trim(vendor)) between 1 and 160),
  category text not null default 'Software & Subscriptions',
  amount numeric(18, 2) not null check (amount > 0),
  currency text not null check (currency in ('USD', 'LRD')),
  billing_cycle text not null check (billing_cycle in ('weekly', 'monthly', 'quarterly', 'annual')),
  next_renewal date not null,
  status text not null default 'active' check (status in ('active', 'paused', 'cancelled')),
  notes text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (id, user_id, currency)
);

create table if not exists public.investments (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  name text not null check (char_length(trim(name)) between 1 and 160),
  asset_type text not null check (char_length(trim(asset_type)) between 1 and 80),
  institution text,
  currency text not null check (currency in ('USD', 'LRD')),
  initial_contribution numeric(18, 2) not null check (initial_contribution > 0),
  purchase_date date not null default current_date,
  status text not null default 'active' check (status in ('active', 'sold')),
  notes text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (id, user_id, currency)
);

create table if not exists public.investment_valuations (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  investment_id uuid not null,
  currency text not null check (currency in ('USD', 'LRD')),
  market_value numeric(18, 2) not null check (market_value >= 0),
  valued_on date not null default current_date,
  notes text,
  created_at timestamptz not null default now(),
  constraint investment_valuations_owner_currency_fk
    foreign key (investment_id, user_id, currency)
    references public.investments (id, user_id, currency)
    on delete cascade
);

alter table public.financial_transactions
  add column if not exists obligation_id uuid,
  add column if not exists subscription_id uuid,
  add column if not exists investment_id uuid;

alter table public.financial_transactions
  drop constraint if exists financial_transactions_transaction_type_check;
alter table public.financial_transactions
  add constraint financial_transactions_transaction_type_check check (
    transaction_type in (
      'income', 'expense', 'transfer', 'debt_repayment',
      'receivable_payment', 'investment_initial', 'investment_contribution', 'investment_withdrawal'
    )
  );

alter table public.financial_transactions
  drop constraint if exists financial_transactions_transfer_accounts_check;
alter table public.financial_transactions
  add constraint financial_transactions_linked_record_check check (
    (
      transaction_type = 'transfer'
      and destination_account_id is not null
      and destination_account_id <> account_id
      and obligation_id is null
      and subscription_id is null
      and investment_id is null
    )
    or (
      transaction_type in ('income', 'expense')
      and destination_account_id is null
      and obligation_id is null
      and investment_id is null
      and (subscription_id is null or transaction_type = 'expense')
    )
    or (
      transaction_type in ('debt_repayment', 'receivable_payment')
      and destination_account_id is null
      and obligation_id is not null
      and subscription_id is null
      and investment_id is null
    )
    or (
      transaction_type in ('investment_initial', 'investment_contribution', 'investment_withdrawal')
      and destination_account_id is null
      and obligation_id is null
      and subscription_id is null
      and investment_id is not null
    )
  );

alter table public.financial_transactions
  add constraint financial_transactions_obligation_fk
    foreign key (obligation_id, user_id, currency)
    references public.financial_obligations (id, user_id, currency)
    on delete restrict,
  add constraint financial_transactions_subscription_fk
    foreign key (subscription_id, user_id, currency)
    references public.subscriptions (id, user_id, currency)
    on delete restrict,
  add constraint financial_transactions_investment_fk
    foreign key (investment_id, user_id, currency)
    references public.investments (id, user_id, currency)
    on delete restrict;

create index if not exists financial_obligations_user_due_idx
  on public.financial_obligations (user_id, due_date);
create index if not exists subscriptions_user_renewal_idx
  on public.subscriptions (user_id, status, next_renewal);
create index if not exists investments_user_status_idx
  on public.investments (user_id, status, name);
create index if not exists investment_valuations_user_latest_idx
  on public.investment_valuations (user_id, investment_id, valued_on desc, created_at desc);
create unique index if not exists financial_transactions_subscription_paid_day_idx
  on public.financial_transactions (subscription_id, transaction_date)
  where subscription_id is not null;

alter table public.financial_obligations enable row level security;
alter table public.subscriptions enable row level security;
alter table public.investments enable row level security;
alter table public.investment_valuations enable row level security;

drop policy if exists "Users manage their own financial obligations" on public.financial_obligations;
create policy "Users manage their own financial obligations"
on public.financial_obligations for all to authenticated
using ((select auth.uid()) = user_id)
with check ((select auth.uid()) = user_id);

drop policy if exists "Users manage their own subscriptions" on public.subscriptions;
create policy "Users manage their own subscriptions"
on public.subscriptions for all to authenticated
using ((select auth.uid()) = user_id)
with check ((select auth.uid()) = user_id);

drop policy if exists "Users manage their own investments" on public.investments;
create policy "Users manage their own investments"
on public.investments for all to authenticated
using ((select auth.uid()) = user_id)
with check ((select auth.uid()) = user_id);

drop policy if exists "Users manage their own investment valuations" on public.investment_valuations;
create policy "Users manage their own investment valuations"
on public.investment_valuations for all to authenticated
using ((select auth.uid()) = user_id)
with check ((select auth.uid()) = user_id);

grant select, insert, update, delete on public.financial_obligations to authenticated;
grant select, insert, update, delete on public.subscriptions to authenticated;
grant select, insert, update, delete on public.investments to authenticated;
grant select, insert, update, delete on public.investment_valuations to authenticated;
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
        when entry.transaction_type in ('expense', 'debt_repayment', 'investment_initial', 'investment_contribution') then -entry.amount
        when entry.transaction_type in ('receivable_payment', 'investment_withdrawal') then entry.amount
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
  and (entry.account_id = account.id or entry.destination_account_id = account.id)
group by account.id, account.user_id, account.name, account.account_type,
  account.currency, account.notes, account.opening_balance, account.is_archived;

create or replace view public.financial_obligation_balances
with (security_invoker = true)
as
select
  obligation.id,
  obligation.user_id,
  obligation.direction,
  obligation.title,
  obligation.counterparty,
  obligation.currency,
  obligation.principal,
  obligation.interest_rate,
  obligation.opened_on,
  obligation.due_date,
  obligation.notes,
  coalesce(sum(payment.amount), 0) as amount_repaid,
  greatest(obligation.principal - coalesce(sum(payment.amount), 0), 0) as outstanding_balance,
  case
    when obligation.principal - coalesce(sum(payment.amount), 0) <= 0 then 'settled'
    when obligation.due_date < current_date then 'overdue'
    else 'active'
  end as status
from public.financial_obligations as obligation
left join public.financial_transactions as payment
  on payment.obligation_id = obligation.id
  and payment.user_id = obligation.user_id
  and payment.transaction_type in ('debt_repayment', 'receivable_payment')
group by obligation.id, obligation.user_id, obligation.direction, obligation.title,
  obligation.counterparty, obligation.currency, obligation.principal, obligation.interest_rate,
  obligation.opened_on, obligation.due_date, obligation.notes;

grant select on public.financial_obligation_balances to authenticated;

create or replace view public.investment_position_summary
with (security_invoker = true)
as
select
  investment.id,
  investment.user_id,
  investment.name,
  investment.asset_type,
  investment.institution,
  investment.currency,
  investment.purchase_date,
  investment.status,
  investment.notes,
  investment.initial_contribution
    + coalesce(sum(case when movement.transaction_type = 'investment_contribution' then movement.amount else 0 end), 0)
    - coalesce(sum(case when movement.transaction_type = 'investment_withdrawal' then movement.amount else 0 end), 0)
    as invested_amount,
  coalesce(latest_valuation.market_value, investment.initial_contribution) as current_value,
  coalesce(latest_valuation.valued_on, investment.purchase_date) as valuation_date,
  coalesce(latest_valuation.market_value, investment.initial_contribution)
    - investment.initial_contribution
    - coalesce(sum(case when movement.transaction_type = 'investment_contribution' then movement.amount else 0 end), 0)
    + coalesce(sum(case when movement.transaction_type = 'investment_withdrawal' then movement.amount else 0 end), 0)
    as unrealized_change
from public.investments as investment
left join public.financial_transactions as movement
  on movement.investment_id = investment.id
  and movement.user_id = investment.user_id
  and movement.transaction_type in ('investment_contribution', 'investment_withdrawal')
left join lateral (
  select valuation.market_value, valuation.valued_on
  from public.investment_valuations as valuation
  where valuation.investment_id = investment.id
    and valuation.user_id = investment.user_id
  order by valuation.valued_on desc, valuation.created_at desc
  limit 1
) as latest_valuation on true
group by investment.id, investment.user_id, investment.name, investment.asset_type,
  investment.institution, investment.currency, investment.purchase_date, investment.status,
  investment.notes, investment.initial_contribution, latest_valuation.market_value,
  latest_valuation.valued_on;

grant select on public.investment_position_summary to authenticated;

create or replace function public.record_obligation_payment(
  p_obligation_id uuid,
  p_account_id uuid,
  p_amount numeric,
  p_paid_on date,
  p_notes text default null
)
returns uuid
language plpgsql
security invoker
set search_path = public, pg_temp
as $$
declare
  obligation public.financial_obligations%rowtype;
  already_paid numeric(18, 2);
  remaining numeric(18, 2);
  new_transaction_id uuid;
begin
  if auth.uid() is null or p_amount is null or p_amount <= 0
      or p_paid_on is null or p_paid_on > current_date then
    raise exception 'A signed-in user, positive payment amount, and valid payment date are required.';
  end if;

  select * into obligation
  from public.financial_obligations
  where id = p_obligation_id and user_id = (select auth.uid())
  for update;

  if not found then
    raise exception 'Obligation not found.';
  end if;

  select coalesce(sum(amount), 0) into already_paid
  from public.financial_transactions
  where obligation_id = obligation.id
    and user_id = obligation.user_id
    and transaction_type in ('debt_repayment', 'receivable_payment');

  remaining := obligation.principal - already_paid;
  if p_amount > remaining then
    raise exception 'Payment exceeds the outstanding principal balance.';
  end if;
  if not exists (
    select 1 from public.financial_accounts
    where id = p_account_id
      and user_id = obligation.user_id
      and currency = obligation.currency
      and not is_archived
  ) then
    raise exception 'Choose an active account in the obligation currency.';
  end if;

  insert into public.financial_transactions (
    user_id, account_id, transaction_type, obligation_id, title, amount,
    currency, reporting_currency, exchange_rate, transaction_date, notes
  ) values (
    obligation.user_id,
    p_account_id,
    case obligation.direction when 'payable' then 'debt_repayment' else 'receivable_payment' end,
    obligation.id,
    case obligation.direction
      when 'payable' then 'Debt repayment: ' || obligation.title
      else 'Receivable payment: ' || obligation.title
    end,
    p_amount,
    obligation.currency,
    obligation.currency,
    1,
    p_paid_on,
    p_notes
  ) returning id into new_transaction_id;

  return new_transaction_id;
end;
$$;

revoke all on function public.record_obligation_payment(uuid, uuid, numeric, date, text) from public, anon;
grant execute on function public.record_obligation_payment(uuid, uuid, numeric, date, text) to authenticated;

create or replace function public.record_subscription_payment(
  p_subscription_id uuid,
  p_account_id uuid,
  p_paid_on date,
  p_reporting_currency text,
  p_exchange_rate numeric,
  p_notes text default null
)
returns uuid
language plpgsql
security invoker
set search_path = public, pg_temp
as $$
declare
  subscription public.subscriptions%rowtype;
  next_due date;
  target_date date;
  last_day_of_month date;
  renewal_day integer;
  cycle_months integer;
  renewal_is_month_end boolean;
  new_transaction_id uuid;
begin
  if auth.uid() is null then
    raise exception 'A signed-in user is required.';
  end if;

  select * into subscription
  from public.subscriptions
  where id = p_subscription_id and user_id = (select auth.uid())
  for update;

  if not found or subscription.status <> 'active' then
    raise exception 'Subscription is missing or not active.';
  end if;
  if p_paid_on is null or p_paid_on > current_date then
    raise exception 'A subscription payment date cannot be in the future.';
  end if;
  if p_exchange_rate is null or p_exchange_rate <= 0
      or p_reporting_currency is null or p_reporting_currency not in ('USD', 'LRD') then
    raise exception 'A valid reporting currency and exchange rate are required.';
  end if;
  if p_reporting_currency = subscription.currency and p_exchange_rate <> 1 then
    raise exception 'The exchange rate must be 1 when currencies match.';
  end if;
  if not exists (
    select 1 from public.financial_accounts
    where id = p_account_id
      and user_id = subscription.user_id
      and currency = subscription.currency
      and not is_archived
  ) then
    raise exception 'Choose an active account in the subscription currency.';
  end if;

  insert into public.financial_transactions (
    user_id, account_id, subscription_id, transaction_type, title, category,
    counterparty, amount, currency, reporting_currency, exchange_rate,
    transaction_date, notes
  ) values (
    subscription.user_id,
    p_account_id,
    subscription.id,
    'expense',
    'Subscription: ' || subscription.title,
    subscription.category,
    subscription.vendor,
    subscription.amount,
    subscription.currency,
    p_reporting_currency,
    p_exchange_rate,
    p_paid_on,
    p_notes
  ) returning id into new_transaction_id;

  renewal_day := extract(day from subscription.next_renewal)::integer;
  renewal_is_month_end := subscription.next_renewal =
    (date_trunc('month', subscription.next_renewal) + interval '1 month - 1 day')::date;
  cycle_months := case subscription.billing_cycle
    when 'monthly' then 1
    when 'quarterly' then 3
    when 'annual' then 12
    else null
  end;
  target_date := greatest(p_paid_on, subscription.next_renewal);
  next_due := subscription.next_renewal;
  while next_due <= target_date loop
    if subscription.billing_cycle = 'weekly' then
      next_due := next_due + 7;
    else
      next_due := (date_trunc('month', next_due)::date + make_interval(months => cycle_months))::date;
      last_day_of_month := (date_trunc('month', next_due) + interval '1 month - 1 day')::date;
      if renewal_is_month_end then
        next_due := last_day_of_month;
      else
        next_due := date_trunc('month', next_due)::date
          + least(renewal_day, extract(day from last_day_of_month)::integer) - 1;
      end if;
    end if;
  end loop;

  update public.subscriptions
  set next_renewal = next_due
  where id = subscription.id and user_id = subscription.user_id;

  return new_transaction_id;
end;
$$;

revoke all on function public.record_subscription_payment(uuid, uuid, date, text, numeric, text) from public, anon;
grant execute on function public.record_subscription_payment(uuid, uuid, date, text, numeric, text) to authenticated;

create or replace function public.create_investment_position(
  p_name text,
  p_asset_type text,
  p_institution text,
  p_currency text,
  p_account_id uuid,
  p_initial_amount numeric,
  p_initial_market_value numeric,
  p_purchase_date date,
  p_reporting_currency text,
  p_exchange_rate numeric,
  p_notes text default null
)
returns uuid
language plpgsql
security invoker
set search_path = public, pg_temp
as $$
declare
  new_investment_id uuid;
  owner_id uuid := (select auth.uid());
begin
  if owner_id is null
      or p_initial_amount is null or p_initial_amount <= 0
      or p_initial_market_value is null or p_initial_market_value < 0
      or p_purchase_date is null or p_purchase_date > current_date
      or p_exchange_rate is null or p_exchange_rate <= 0
      or p_reporting_currency is null or p_reporting_currency not in ('USD', 'LRD') then
    raise exception 'A signed-in user, positive contribution, and valid market value and exchange rate are required.';
  end if;
  if p_reporting_currency = p_currency and p_exchange_rate <> 1 then
    raise exception 'The exchange rate must be 1 when currencies match.';
  end if;
  if not exists (
    select 1 from public.financial_accounts
    where id = p_account_id
      and user_id = owner_id
      and currency = p_currency
      and not is_archived
  ) then
    raise exception 'Choose an active funding account in the investment currency.';
  end if;

  insert into public.investments (
    user_id, name, asset_type, institution, currency, initial_contribution, purchase_date, notes
  ) values (
    owner_id, p_name, p_asset_type, p_institution, p_currency, p_initial_amount, p_purchase_date, p_notes
  ) returning id into new_investment_id;

  insert into public.financial_transactions (
    user_id, account_id, investment_id, transaction_type, title, amount,
    currency, reporting_currency, exchange_rate, transaction_date, notes
  ) values (
    owner_id, p_account_id, new_investment_id, 'investment_initial',
    'Initial investment: ' || p_name, p_initial_amount, p_currency,
    p_reporting_currency, p_exchange_rate, p_purchase_date, p_notes
  );

  insert into public.investment_valuations (
    user_id, investment_id, currency, market_value, valued_on, notes
  ) values (
    owner_id, new_investment_id, p_currency, p_initial_market_value, p_purchase_date, 'Initial valuation'
  );

  return new_investment_id;
end;
$$;

revoke all on function public.create_investment_position(text, text, text, text, uuid, numeric, numeric, date, text, numeric, text) from public, anon;
grant execute on function public.create_investment_position(text, text, text, text, uuid, numeric, numeric, date, text, numeric, text) to authenticated;

create or replace function public.record_investment_movement(
  p_investment_id uuid,
  p_account_id uuid,
  p_movement_type text,
  p_amount numeric,
  p_moved_on date,
  p_reporting_currency text,
  p_exchange_rate numeric,
  p_notes text default null
)
returns uuid
language plpgsql
security invoker
set search_path = public, pg_temp
as $$
declare
  investment public.investments%rowtype;
  invested numeric(18, 2);
  withdrawn numeric(18, 2);
  new_transaction_id uuid;
begin
  if auth.uid() is null or p_amount is null or p_amount <= 0
      or p_moved_on is null or p_moved_on > current_date
      or p_exchange_rate is null or p_exchange_rate <= 0
      or p_reporting_currency is null or p_reporting_currency not in ('USD', 'LRD') then
    raise exception 'A signed-in user, positive amount, and valid exchange rate are required.';
  end if;
  if p_movement_type not in ('investment_contribution', 'investment_withdrawal') then
    raise exception 'Unsupported investment movement.';
  end if;

  select * into investment
  from public.investments
  where id = p_investment_id and user_id = (select auth.uid())
  for update;
  if not found or investment.status <> 'active' then
    raise exception 'Investment is missing or is no longer active.';
  end if;
  if p_reporting_currency = investment.currency and p_exchange_rate <> 1 then
    raise exception 'The exchange rate must be 1 when currencies match.';
  end if;
  if not exists (
    select 1 from public.financial_accounts
    where id = p_account_id
      and user_id = investment.user_id
      and currency = investment.currency
      and not is_archived
  ) then
    raise exception 'Choose an active account in the investment currency.';
  end if;

  select
    investment.initial_contribution
      + coalesce(sum(case when transaction_type = 'investment_contribution' then amount else 0 end), 0),
    coalesce(sum(case when transaction_type = 'investment_withdrawal' then amount else 0 end), 0)
  into invested, withdrawn
  from public.financial_transactions
  where investment_id = investment.id and user_id = investment.user_id;

  if p_movement_type = 'investment_withdrawal' and p_amount > invested - withdrawn then
    raise exception 'Withdrawal exceeds the invested principal still held.';
  end if;

  insert into public.financial_transactions (
    user_id, account_id, investment_id, transaction_type, title, amount,
    currency, reporting_currency, exchange_rate, transaction_date, notes
  ) values (
    investment.user_id, p_account_id, investment.id, p_movement_type,
    case p_movement_type
      when 'investment_contribution' then 'Investment contribution: ' || investment.name
      else 'Investment withdrawal: ' || investment.name
    end,
    p_amount, investment.currency, p_reporting_currency, p_exchange_rate, p_moved_on, p_notes
  ) returning id into new_transaction_id;

  return new_transaction_id;
end;
$$;

revoke all on function public.record_investment_movement(uuid, uuid, text, numeric, date, text, numeric, text) from public, anon;
grant execute on function public.record_investment_movement(uuid, uuid, text, numeric, date, text, numeric, text) to authenticated;

drop trigger if exists set_financial_obligations_updated_at on public.financial_obligations;
create trigger set_financial_obligations_updated_at
before update on public.financial_obligations
for each row execute function public.set_updated_at();

drop trigger if exists set_subscriptions_updated_at on public.subscriptions;
create trigger set_subscriptions_updated_at
before update on public.subscriptions
for each row execute function public.set_updated_at();

drop trigger if exists set_investments_updated_at on public.investments;
create trigger set_investments_updated_at
before update on public.investments
for each row execute function public.set_updated_at();

drop trigger if exists audit_obligation_changes on public.financial_obligations;
create trigger audit_obligation_changes
after insert or update or delete on public.financial_obligations
for each row execute function public.audit_personal_record_changes();

drop trigger if exists audit_subscription_changes on public.subscriptions;
create trigger audit_subscription_changes
after insert or update or delete on public.subscriptions
for each row execute function public.audit_personal_record_changes();

drop trigger if exists audit_investment_changes on public.investments;
create trigger audit_investment_changes
after insert or update or delete on public.investments
for each row execute function public.audit_personal_record_changes();

drop trigger if exists audit_investment_valuation_changes on public.investment_valuations;
create trigger audit_investment_valuation_changes
after insert or update or delete on public.investment_valuations
for each row execute function public.audit_personal_record_changes();

notify pgrst, 'reload schema';
