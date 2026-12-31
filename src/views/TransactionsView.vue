<script setup lang="ts">
import { computed, onMounted, reactive, ref, watch } from 'vue'
import { RouterLink, useRoute } from 'vue-router'
import { Plus, Search, X } from '@lucide/vue'
import { supabase } from '../lib/supabase'
import {
  currentLocalDate, expenseCategories, expenseClassifications, incomeCategories,
  type Currency, type FinancialAccount, type FinancialTransaction, type ManualTransactionType,
} from '../lib/finance'
import { formatCurrency } from '../lib/format'
import { getErrorMessage } from '../lib/errors'
import { useAuthStore } from '../stores/auth'

const route = useRoute()
const auth = useAuthStore()
const accounts = ref<FinancialAccount[]>([])
const transactions = ref<FinancialTransaction[]>([])
const defaultCurrency = ref<Currency>('USD')
const loading = ref(true)
const loadingMore = ref(false)
const saving = ref(false)
const deletingId = ref<string | null>(null)
const hasMore = ref(false)
const formOpen = ref(false)
const editingId = ref<string | null>(null)
const error = ref('')
const message = ref('')
const search = ref('')

const form = reactive({
  transaction_type: 'expense' as ManualTransactionType,
  title: '',
  category: '',
  counterparty: '',
  payment_method: '',
  classification: '',
  amount: '',
  account_id: '',
  destination_account_id: '',
  reporting_currency: 'USD' as Currency,
  exchange_rate: '1',
  transaction_date: currentLocalDate(),
  notes: '',
})

const pageType = computed((): ManualTransactionType | 'all' => {
  if (route.path === '/income') return 'income'
  if (route.path === '/expenses') return 'expense'
  return 'all'
})

const defaultTransactionType = computed<ManualTransactionType>(() => {
  if (pageType.value !== 'all') return pageType.value
  return route.query.type === 'transfer' ? 'transfer' : 'expense'
})

const pageTitle = computed(() => pageType.value === 'income'
  ? 'Income'
  : pageType.value === 'expense' ? 'Expenses' : 'Transactions',
)

const selectedAccount = computed(() =>
  accounts.value.find((account) => account.id === form.account_id),
)

const effectiveCurrency = computed(() => selectedAccount.value?.currency ?? 'USD')

const categories = computed(() =>
  form.transaction_type === 'income' ? incomeCategories : expenseCategories,
)

const filteredTransactions = computed(() => {
  const query = search.value.trim().toLocaleLowerCase()
  return transactions.value.filter((entry) => {
    if (pageType.value !== 'all' && entry.transaction_type !== pageType.value) return false
    if (!query) return true
    return [entry.title, entry.category, entry.counterparty]
      .some((value) => value?.toLocaleLowerCase().includes(query))
  })
})

const destinationAccounts = computed(() => accounts.value.filter((account) =>
  !account.is_archived &&
  account.currency === effectiveCurrency.value &&
  account.id !== form.account_id,
))

const sourceAccounts = computed(() => accounts.value.filter((account) =>
  !account.is_archived || account.id === form.account_id,
))

onMounted(async () => {
  await loadData()
  if (route.query.new === '1') openCreateForm()
})

watch(() => route.path, async () => {
  form.transaction_type = pageType.value === 'all' ? 'expense' : pageType.value
  await loadTransactions(true)
})

watch(() => route.query.new, (value) => {
  if (value === '1') openCreateForm()
})

async function loadData() {
  error.value = ''
  loading.value = true
  if (!supabase || !auth.user) {
    error.value = 'Sign in with Supabase configured to manage transactions.'
    loading.value = false
    return
  }
  try {
    const [accountResult, profileResult] = await Promise.all([
      supabase.from('financial_account_balances')
        .select('account_id, name, account_type, currency, current_balance, is_archived')
        .order('name'),
      supabase.from('profiles').select('default_currency').eq('id', auth.user.id).maybeSingle(),
    ])
    if (accountResult.error) throw accountResult.error
    if (profileResult.error) throw profileResult.error
    accounts.value = (accountResult.data ?? []).map((account) => ({
      id: account.account_id,
      name: account.name,
      account_type: account.account_type,
      currency: account.currency,
      current_balance: account.current_balance,
      is_archived: account.is_archived,
    }))
    defaultCurrency.value = profileResult.data?.default_currency ?? 'USD'
    form.reporting_currency = defaultCurrency.value
    if (!form.account_id) {
      form.account_id = accounts.value.find((account) => !account.is_archived)?.id ?? ''
      updateConversionRate()
    }
    await loadTransactions(true)
  } catch (caught) {
    error.value = getErrorMessage(caught, 'Could not load financial records.')
    loading.value = false
  }
}

async function loadTransactions(reset: boolean) {
  if (!supabase || !auth.user) return
  if (reset) {
    loading.value = true
    transactions.value = []
  } else {
    loadingMore.value = true
  }
  error.value = ''
  try {
    const offset = reset ? 0 : transactions.value.length
    let query = supabase
      .from('financial_transactions')
      .select('id, account_id, destination_account_id, obligation_id, subscription_id, investment_id, transaction_type, title, category, counterparty, payment_method, classification, amount, currency, reporting_currency, exchange_rate, reporting_amount, transaction_date, notes, created_at')
      .order('transaction_date', { ascending: false })
      .order('created_at', { ascending: false })
      .order('id', { ascending: false })
    if (pageType.value !== 'all') query = query.eq('transaction_type', pageType.value)
    const { data, error: queryError } = await query.range(offset, offset + 99)
    if (queryError) throw queryError
    const rows = data ?? []
    transactions.value = reset ? rows : [...transactions.value, ...rows]
    hasMore.value = rows.length === 100
  } catch (caught) {
    error.value = getErrorMessage(caught, 'Could not load transactions.')
  } finally {
    loading.value = false
    loadingMore.value = false
  }
}

function resetForm() {
  editingId.value = null
  form.transaction_type = defaultTransactionType.value
  form.title = ''
  form.category = ''
  form.counterparty = ''
  form.payment_method = ''
  form.classification = ''
  form.amount = ''
  const requestedSource = typeof route.query.account_id === 'string' ? route.query.account_id : ''
  const requestedDestination = typeof route.query.destination_account_id === 'string' ? route.query.destination_account_id : ''
  const sourceAccount = accounts.value.find((account) =>
    account.id === requestedSource && !account.is_archived,
  ) ?? accounts.value.find((account) => !account.is_archived)
  form.account_id = sourceAccount?.id ?? ''
  form.destination_account_id = ''
  form.reporting_currency = defaultCurrency.value
  form.exchange_rate = '1'
  form.transaction_date = currentLocalDate()
  form.notes = ''
  updateConversionRate()
  if (requestedDestination && destinationAccounts.value.some((account) => account.id === requestedDestination)) {
    form.destination_account_id = requestedDestination
  }
}

function openCreateForm() {
  resetForm()
  formOpen.value = true
  message.value = ''
}

function updateConversionRate() {
  if (form.transaction_type === 'transfer') {
    form.reporting_currency = effectiveCurrency.value
    form.exchange_rate = '1'
  } else {
    form.exchange_rate = effectiveCurrency.value === form.reporting_currency ? '1' : ''
  }
}

function handleTypeChange() {
  form.destination_account_id = ''
  form.category = ''
  updateConversionRate()
}

function handleReportingCurrencyChange() {
  updateConversionRate()
}

function editTransaction(entry: FinancialTransaction) {
  if (entry.transaction_type !== 'income' &&
      entry.transaction_type !== 'expense' &&
      entry.transaction_type !== 'transfer') return
  editingId.value = entry.id
  form.transaction_type = entry.transaction_type
  form.title = entry.title
  form.category = entry.category ?? ''
  form.counterparty = entry.counterparty ?? ''
  form.payment_method = entry.payment_method ?? ''
  form.classification = entry.classification ?? ''
  form.amount = String(entry.amount)
  form.account_id = entry.account_id
  form.destination_account_id = entry.destination_account_id ?? ''
  form.reporting_currency = entry.reporting_currency
  form.exchange_rate = String(entry.exchange_rate)
  form.transaction_date = entry.transaction_date
  form.notes = entry.notes ?? ''
  formOpen.value = true
  message.value = ''
}

async function saveTransaction() {
  error.value = ''
  message.value = ''
  if (!supabase || !auth.user) {
    error.value = 'Sign in to save a transaction.'
    return
  }
  const amount = Number(form.amount)
  const exchangeRate = Number(form.exchange_rate)
  if (!Number.isFinite(amount) || amount <= 0) {
    error.value = 'Enter an amount greater than zero.'
    return
  }
  if (!Number.isFinite(exchangeRate) || exchangeRate <= 0) {
    error.value = 'Enter a valid exchange rate greater than zero.'
    return
  }
  if (!form.account_id) {
    error.value = 'Create or select an account before recording a transaction.'
    return
  }
  if (form.transaction_type === 'transfer' && !form.destination_account_id) {
    error.value = 'Select a destination account for this transfer.'
    return
  }
  saving.value = true
  const isEditing = Boolean(editingId.value)
  try {
    const values = {
      user_id: auth.user.id,
      account_id: form.account_id,
      destination_account_id: form.transaction_type === 'transfer' ? form.destination_account_id : null,
      transaction_type: form.transaction_type,
      title: form.title.trim(),
      category: form.category || null,
      counterparty: form.counterparty.trim() || null,
      payment_method: form.payment_method || null,
      classification: form.transaction_type === 'expense' ? form.classification || null : null,
      amount,
      currency: effectiveCurrency.value,
      reporting_currency: form.reporting_currency,
      exchange_rate: exchangeRate,
      transaction_date: form.transaction_date,
      notes: form.notes.trim() || null,
    }
    const result = editingId.value
      ? await supabase.from('financial_transactions').update(values)
        .eq('id', editingId.value).eq('user_id', auth.user.id)
      : await supabase.from('financial_transactions').insert(values)
    if (result.error) throw result.error
    formOpen.value = false
    resetForm()
    message.value = isEditing ? 'Transaction updated.' : 'Transaction recorded.'
    await loadData()
  } catch (caught) {
    error.value = getErrorMessage(caught, 'Could not save transaction.')
  } finally {
    saving.value = false
  }
}

async function deleteTransaction(entry: FinancialTransaction) {
  if (!supabase || !auth.user) return
  if (!window.confirm(`Delete "${entry.title}"? This will update the linked account balance.`)) return
  error.value = ''
  message.value = ''
  deletingId.value = entry.id
  try {
    const { error: deleteError } = await supabase.from('financial_transactions')
      .delete().eq('id', entry.id).eq('user_id', auth.user.id)
    if (deleteError) throw deleteError
    message.value = 'Transaction deleted.'
    await loadData()
  } catch (caught) {
    error.value = getErrorMessage(caught, 'Could not delete transaction.')
  } finally {
    deletingId.value = null
  }
}

function accountName(id: string | null) {
  return accounts.value.find((account) => account.id === id)?.name ?? 'Unknown account'
}

function linkedModule(entry: FinancialTransaction) {
  if (entry.obligation_id) return entry.transaction_type === 'receivable_payment'
    ? { label: 'Receivable', path: '/receivables' }
    : { label: 'Debt', path: '/debts' }
  if (entry.subscription_id) return { label: 'Subscription', path: '/subscriptions' }
  if (entry.investment_id) return { label: 'Investment', path: '/investments' }
  return null
}

function transactionLabel(entry: FinancialTransaction) {
  switch (entry.transaction_type) {
    case 'transfer': return 'Transfer'
    case 'debt_repayment': return 'Debt repayment'
    case 'receivable_payment': return 'Receivable payment'
    case 'investment_initial': return 'Initial investment'
    case 'investment_contribution': return 'Investment contribution'
    case 'investment_withdrawal': return 'Investment withdrawal'
    default: return entry.category || '—'
  }
}

function isOutflow(entry: FinancialTransaction) {
  return ['expense', 'transfer', 'debt_repayment', 'investment_initial', 'investment_contribution']
    .includes(entry.transaction_type)
}

function rowAmount(entry: FinancialTransaction) {
  const sign = isOutflow(entry) ? '−' : '+'
  return `${sign}${formatCurrency(entry.amount, entry.currency)}`
}
</script>

<template>
  <div class="space-y-5">
    <div class="flex flex-wrap items-end justify-between gap-3">
      <div>
        <p class="text-sm text-slate-500">Personal finance</p>
        <h2 class="mt-1 text-2xl font-semibold">{{ pageTitle }}</h2>
        <p class="mt-1 text-sm text-slate-500">Transfers move money between accounts and are excluded from income and expense totals.</p>
      </div>
      <button class="inline-flex h-10 items-center gap-2 rounded-md bg-slate-900 px-4 text-sm font-medium text-white dark:bg-slate-100 dark:text-slate-950" @click="openCreateForm">
        <Plus :size="16" /> Add {{ pageType === 'income' ? 'income' : pageType === 'expense' ? 'expense' : 'transaction' }}
      </button>
    </div>

    <div v-if="!accounts.length && !loading" class="rounded-lg border border-amber-300 bg-amber-50 p-4 text-sm text-amber-900 dark:border-amber-900 dark:bg-amber-950 dark:text-amber-200">
      Create a financial account before recording income, expenses, or transfers.
      <RouterLink to="/wallets?new=1" class="ml-1 font-semibold underline">Add an account</RouterLink>
    </div>

    <p v-if="error" role="alert" class="rounded-md bg-red-50 px-3 py-2 text-sm text-red-700 dark:bg-red-950 dark:text-red-300">{{ error }}</p>
    <p v-if="message" role="status" class="text-sm text-emerald-700 dark:text-emerald-400">{{ message }}</p>

    <section v-if="formOpen" class="rounded-lg border border-slate-200 bg-white p-5 dark:border-slate-800 dark:bg-slate-900">
      <div class="flex items-center justify-between">
        <h3 class="font-semibold">{{ editingId ? 'Edit transaction' : 'New transaction' }}</h3>
        <button class="rounded p-1 hover:bg-slate-100 dark:hover:bg-slate-800" aria-label="Close transaction form" @click="formOpen = false"><X :size="18" /></button>
      </div>
      <form class="mt-4 grid gap-4 sm:grid-cols-2 lg:grid-cols-3" @submit.prevent="saveTransaction">
        <label v-if="pageType === 'all'" class="text-sm font-medium">Type
          <select v-model="form.transaction_type" class="mt-1 h-10 w-full rounded-md border border-slate-300 bg-white px-3 dark:border-slate-700 dark:bg-slate-950" @change="handleTypeChange">
            <option value="income">Income</option><option value="expense">Expense</option><option value="transfer">Transfer</option>
          </select>
        </label>
        <label class="text-sm font-medium sm:col-span-2">Title
          <input v-model="form.title" required maxlength="160" placeholder="What was this transaction for?" class="mt-1 h-10 w-full rounded-md border border-slate-300 px-3 dark:border-slate-700 dark:bg-slate-950" />
        </label>
        <label class="text-sm font-medium">{{ form.transaction_type === 'transfer' ? 'From account' : 'Account' }}
          <select v-model="form.account_id" required class="mt-1 h-10 w-full rounded-md border border-slate-300 bg-white px-3 dark:border-slate-700 dark:bg-slate-950" @change="updateConversionRate">
            <option value="" disabled>Select account</option>
            <option v-for="account in sourceAccounts" :key="account.id" :value="account.id" :disabled="account.is_archived">{{ account.name }} · {{ account.currency }}{{ account.is_archived ? ' (archived)' : '' }}</option>
          </select>
        </label>
        <label v-if="form.transaction_type === 'transfer'" class="text-sm font-medium">To account
          <select v-model="form.destination_account_id" required class="mt-1 h-10 w-full rounded-md border border-slate-300 bg-white px-3 dark:border-slate-700 dark:bg-slate-950">
            <option value="" disabled>Select destination</option>
            <option v-for="account in destinationAccounts" :key="account.id" :value="account.id">{{ account.name }} · {{ account.currency }}</option>
          </select>
        </label>
        <label class="text-sm font-medium">Amount ({{ effectiveCurrency }})
          <input v-model="form.amount" type="number" min="0.01" step="0.01" required class="mt-1 h-10 w-full rounded-md border border-slate-300 px-3 dark:border-slate-700 dark:bg-slate-950" />
        </label>
        <label v-if="form.transaction_type !== 'transfer'" class="text-sm font-medium">Category
          <select v-model="form.category" class="mt-1 h-10 w-full rounded-md border border-slate-300 bg-white px-3 dark:border-slate-700 dark:bg-slate-950">
            <option value="">Uncategorized</option>
            <option v-for="category in categories" :key="category" :value="category">{{ category }}</option>
          </select>
        </label>
        <label class="text-sm font-medium">Date
          <input v-model="form.transaction_date" type="date" required class="mt-1 h-10 w-full rounded-md border border-slate-300 px-3 dark:border-slate-700 dark:bg-slate-950" />
        </label>
        <template v-if="form.transaction_type !== 'transfer'">
          <label class="text-sm font-medium">Reporting currency
            <select v-model="form.reporting_currency" class="mt-1 h-10 w-full rounded-md border border-slate-300 bg-white px-3 dark:border-slate-700 dark:bg-slate-950" @change="handleReportingCurrencyChange">
              <option value="USD">USD</option><option value="LRD">LRD</option>
            </select>
          </label>
          <label class="text-sm font-medium">Exchange rate
            <input v-model="form.exchange_rate" type="number" min="0.00000001" step="0.00000001" required :disabled="effectiveCurrency === form.reporting_currency" class="mt-1 h-10 w-full rounded-md border border-slate-300 px-3 disabled:opacity-60 dark:border-slate-700 dark:bg-slate-950" />
            <small class="mt-1 block font-normal text-slate-500">1 {{ effectiveCurrency }} = {{ form.exchange_rate || '—' }} {{ form.reporting_currency }}</small>
          </label>
          <label v-if="form.transaction_type === 'income'" class="text-sm font-medium">Income source
            <input v-model="form.counterparty" maxlength="160" placeholder="Employer, client, or other source" class="mt-1 h-10 w-full rounded-md border border-slate-300 px-3 dark:border-slate-700 dark:bg-slate-950" />
          </label>
          <label v-else class="text-sm font-medium">Merchant / recipient
            <input v-model="form.counterparty" maxlength="160" placeholder="Who was paid?" class="mt-1 h-10 w-full rounded-md border border-slate-300 px-3 dark:border-slate-700 dark:bg-slate-950" />
          </label>
          <label v-if="form.transaction_type === 'expense'" class="text-sm font-medium">Classification
            <select v-model="form.classification" class="mt-1 h-10 w-full rounded-md border border-slate-300 bg-white px-3 dark:border-slate-700 dark:bg-slate-950">
              <option value="">Not specified</option>
              <option v-for="item in expenseClassifications" :key="item.value" :value="item.value">{{ item.label }}</option>
            </select>
          </label>
          <label class="text-sm font-medium">Payment method
            <select v-model="form.payment_method" class="mt-1 h-10 w-full rounded-md border border-slate-300 bg-white px-3 dark:border-slate-700 dark:bg-slate-950">
              <option value="">Not specified</option><option>Cash</option><option>Bank transfer</option><option>Mobile money</option><option>Debit card</option><option>Credit card</option><option>Other</option>
            </select>
          </label>
        </template>
        <label class="text-sm font-medium sm:col-span-2 lg:col-span-3">Notes
          <textarea v-model="form.notes" maxlength="2000" rows="2" class="mt-1 w-full rounded-md border border-slate-300 px-3 py-2 dark:border-slate-700 dark:bg-slate-950"></textarea>
        </label>
        <div class="flex gap-2 sm:col-span-2 lg:col-span-3">
          <button :disabled="saving || !accounts.length" class="h-10 rounded-md bg-slate-900 px-4 text-sm text-white disabled:opacity-50 dark:bg-slate-100 dark:text-slate-950">{{ saving ? 'Saving…' : editingId ? 'Save changes' : 'Record transaction' }}</button>
          <button type="button" class="h-10 rounded-md border border-slate-300 px-4 text-sm dark:border-slate-700" @click="formOpen = false">Cancel</button>
        </div>
      </form>
    </section>

    <section class="overflow-hidden rounded-lg border border-slate-200 bg-white dark:border-slate-800 dark:bg-slate-900">
      <div class="flex flex-wrap items-center justify-between gap-3 border-b border-slate-200 p-4 dark:border-slate-800">
        <h3 class="font-semibold">Recent {{ pageTitle.toLocaleLowerCase() }}</h3>
        <label class="relative block w-full max-w-xs">
          <Search :size="16" class="absolute left-3 top-2.5 text-slate-400" />
          <input v-model="search" class="h-9 w-full rounded-md border border-slate-200 bg-transparent pl-9 pr-3 text-sm dark:border-slate-700" placeholder="Filter records" aria-label="Filter transactions" />
        </label>
      </div>
      <p v-if="loading" role="status" class="p-5 text-sm text-slate-500">Loading transactions…</p>
      <div v-else-if="!filteredTransactions.length" class="p-8 text-center">
        <p class="font-medium">No {{ pageTitle.toLocaleLowerCase() }} recorded</p>
        <p class="mt-1 text-sm text-slate-500">Your saved records will appear here.</p>
      </div>
      <div v-else class="overflow-x-auto">
        <table class="w-full min-w-[780px] text-left text-sm">
          <thead class="bg-slate-50 text-xs uppercase tracking-wide text-slate-500 dark:bg-slate-950">
            <tr><th class="px-4 py-3 font-medium">Date</th><th class="px-4 py-3 font-medium">Description</th><th class="px-4 py-3 font-medium">Account</th><th class="px-4 py-3 font-medium">Category</th><th class="px-4 py-3 text-right font-medium">Amount</th><th class="px-4 py-3 text-right font-medium">Actions</th></tr>
          </thead>
          <tbody class="divide-y divide-slate-100 dark:divide-slate-800">
            <tr v-for="entry in filteredTransactions" :key="entry.id">
              <td class="whitespace-nowrap px-4 py-3 text-slate-500">{{ entry.transaction_date }}</td>
              <td class="px-4 py-3"><p class="font-medium">{{ entry.title }}</p><p v-if="entry.counterparty" class="mt-0.5 text-xs text-slate-500">{{ entry.counterparty }}</p></td>
              <td class="px-4 py-3">{{ accountName(entry.account_id) }}<span v-if="entry.destination_account_id"> → {{ accountName(entry.destination_account_id) }}</span></td>
              <td class="px-4 py-3">
                {{ transactionLabel(entry) }}
                <RouterLink v-if="linkedModule(entry)" :to="linkedModule(entry)!.path" class="ml-1 text-xs underline">{{ linkedModule(entry)!.label }} details</RouterLink>
              </td>
              <td class="whitespace-nowrap px-4 py-3 text-right font-medium tabular-nums" :class="isOutflow(entry) ? 'text-red-600' : entry.transaction_type === 'income' || entry.transaction_type === 'receivable_payment' || entry.transaction_type === 'investment_withdrawal' ? 'text-emerald-700 dark:text-emerald-400' : ''">{{ rowAmount(entry) }}</td>
              <td class="whitespace-nowrap px-4 py-3 text-right">
                <template v-if="!linkedModule(entry)">
                  <button class="mr-3 underline" @click="editTransaction(entry)">Edit</button>
                  <button :disabled="deletingId === entry.id" class="text-red-600 underline disabled:opacity-50" @click="deleteTransaction(entry)">{{ deletingId === entry.id ? 'Deleting…' : 'Delete' }}</button>
                </template>
                <span v-else class="text-xs text-slate-500">Managed in module</span>
              </td>
            </tr>
          </tbody>
        </table>
      </div>
      <div v-if="hasMore" class="border-t border-slate-200 p-3 text-center dark:border-slate-800">
        <button :disabled="loadingMore" class="text-sm font-medium underline disabled:opacity-50" @click="loadTransactions(false)">{{ loadingMore ? 'Loading…' : 'Load more' }}</button>
      </div>
    </section>
  </div>
</template>
