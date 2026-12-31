export type Currency = 'USD' | 'LRD'
export type AccountType = 'cash' | 'bank' | 'mobile_money' | 'savings' | 'digital_wallet' | 'other'
export type ManualTransactionType = 'income' | 'expense' | 'transfer'
export type TransactionType =
  | ManualTransactionType
  | 'debt_repayment'
  | 'receivable_payment'
  | 'investment_initial'
  | 'investment_contribution'
  | 'investment_withdrawal'

export type FinancialAccount = {
  id: string
  name: string
  account_type: AccountType
  currency: Currency
  opening_balance?: number | string
  is_archived: boolean
  notes?: string | null
  current_balance?: number | string
}

export type FinancialTransaction = {
  id: string
  account_id: string
  destination_account_id: string | null
  obligation_id?: string | null
  subscription_id?: string | null
  investment_id?: string | null
  transaction_type: TransactionType
  title: string
  category: string | null
  counterparty: string | null
  payment_method: string | null
  classification: string | null
  amount: number | string
  currency: Currency
  reporting_currency: Currency
  exchange_rate: number | string
  reporting_amount: number | string
  transaction_date: string
  notes: string | null
  created_at: string
}

export const accountTypes: Array<{ value: AccountType; label: string }> = [
  { value: 'cash', label: 'Cash' },
  { value: 'bank', label: 'Bank account' },
  { value: 'mobile_money', label: 'Mobile money' },
  { value: 'savings', label: 'Savings account' },
  { value: 'digital_wallet', label: 'Digital wallet' },
  { value: 'other', label: 'Other' },
]

export const expenseCategories = [
  'Food & Groceries',
  'Transportation',
  'Housing & Utilities',
  'Education',
  'Health',
  'Internet & Communication',
  'Technology',
  'Software & Subscriptions',
  'Business & Projects',
  'Clothing & Personal Care',
  'Family Support',
  'Entertainment',
  'Gifts & Donations',
  'Travel',
  'Emergency',
  'Other',
]

export const incomeCategories = [
  'Salary',
  'Freelance',
  'Business',
  'Gift',
  'Allowance',
  'Bonus',
  'Investment return',
  'Other',
]

export const expenseClassifications = [
  { value: 'essential', label: 'Essential' },
  { value: 'non_essential', label: 'Non-essential' },
  { value: 'emergency', label: 'Emergency' },
  { value: 'personal', label: 'Personal' },
  { value: 'business', label: 'Business' },
  { value: 'family_support', label: 'Family support' },
]

export function currentLocalDate(timeZone = 'Africa/Monrovia') {
  const parts = new Intl.DateTimeFormat('en-CA', {
    timeZone,
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
  }).formatToParts(new Date())
  const values = Object.fromEntries(parts.map(({ type, value }) => [type, value]))
  return `${values.year}-${values.month}-${values.day}`
}

export function getPeriodDates(period: string, startDate: string, endDate: string, now = new Date()) {
  const today = new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), now.getUTCDate()))
  const end = today.toISOString().slice(0, 10)
  const start = new Date(today)

  if (period === 'today') return { start: end, end }
  if (period === 'all') return { start: null, end: null }
  if (period === 'week') {
    start.setUTCDate(start.getUTCDate() - ((start.getUTCDay() + 6) % 7))
    return { start: start.toISOString().slice(0, 10), end }
  }
  if (period === 'quarter') {
    start.setUTCMonth(Math.floor(start.getUTCMonth() / 3) * 3, 1)
    return { start: start.toISOString().slice(0, 10), end }
  }
  if (period === 'year') {
    start.setUTCMonth(0, 1)
    return { start: start.toISOString().slice(0, 10), end }
  }
  if (period === 'custom') {
    return { start: startDate || null, end: endDate || null }
  }
  start.setUTCDate(1)
  return { start: start.toISOString().slice(0, 10), end }
}
