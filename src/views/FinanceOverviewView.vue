<script setup lang="ts">
import { computed, onMounted, ref, watch } from 'vue'
import { RouterLink } from 'vue-router'
import { ArrowDownLeft, ArrowUpRight, Plus, Wallet } from '@lucide/vue'
import { supabase } from '../lib/supabase'
import { getPeriodDates, type Currency, type FinancialTransaction } from '../lib/finance'
import { formatCurrency } from '../lib/format'
import { useAuthStore } from '../stores/auth'

type Summary = {
  reporting_currency: Currency
  income: string | number
  expenses: string | number
  net_cash_flow: string | number
  transaction_count: string | number
}

type AccountBalance = {
  account_id: string
  name: string
  account_type: string
  currency: Currency
  current_balance: string | number
  is_archived: boolean
}

const auth = useAuthStore()
const period = ref('month')
const customStart = ref('')
const customEnd = ref('')
const currency = ref<Currency>('USD')
const summary = ref<Summary | null>(null)
const accounts = ref<AccountBalance[]>([])
const recentTransactions = ref<FinancialTransaction[]>([])
const loading = ref(true)
const error = ref('')
const range = computed(() => getPeriodDates(period.value, customStart.value, customEnd.value))

const activeAccounts = computed(() => accounts.value.filter((account) => !account.is_archived))
const balanceTotal = computed(() => activeAccounts.value
  .filter((account) => account.currency === currency.value)
  .reduce((total, account) => total + Number(account.current_balance), 0))

onMounted(loadOverview)
watch([period, customStart, customEnd, currency], loadOverview)

async function loadOverview() {
  if (!supabase || !auth.user) {
    error.value = 'Sign in with Supabase configured to view financial records.'
    loading.value = false
    return
  }
  loading.value = true
  error.value = ''
  summary.value = null
  try {
    if (range.value.start && range.value.end && range.value.start > range.value.end) {
      summary.value = null
      error.value = 'The custom range start must be on or before its end.'
      return
    }
    const [summaryResult, accountsResult, transactionsResult] = await Promise.all([
      supabase.rpc('get_financial_summary', {
        p_start: range.value.start,
        p_end: range.value.end,
      }),
      supabase.from('financial_account_balances')
        .select('account_id, name, account_type, currency, current_balance, is_archived')
        .eq('is_archived', false).order('name'),
      supabase.from('financial_transactions')
        .select('id, account_id, destination_account_id, transaction_type, title, category, counterparty, payment_method, classification, amount, currency, reporting_currency, exchange_rate, reporting_amount, transaction_date, notes, created_at')
        .order('transaction_date', { ascending: false })
        .order('created_at', { ascending: false })
        .limit(8),
    ])
    if (summaryResult.error) throw summaryResult.error
    if (accountsResult.error) throw accountsResult.error
    if (transactionsResult.error) throw transactionsResult.error
    const summaryRows = (summaryResult.data ?? []) as Summary[]
    summary.value = summaryRows.find((item) => item.reporting_currency === currency.value) ?? null
    accounts.value = accountsResult.data ?? []
    recentTransactions.value = transactionsResult.data ?? []
  } catch (caught) {
    error.value = caught instanceof Error ? caught.message : 'Could not load financial overview.'
  } finally {
    loading.value = false
  }
}

function rowAmount(entry: FinancialTransaction) {
  const sign = entry.transaction_type === 'expense' || entry.transaction_type === 'transfer' ? '−' : '+'
  return `${sign}${formatCurrency(entry.amount, entry.currency)}`
}
</script>

<template>
  <div class="space-y-5">
    <div class="flex flex-wrap items-end justify-between gap-3">
      <div>
        <p class="text-sm text-slate-500">Personal finance</p>
        <h2 class="mt-1 text-2xl font-semibold">Financial overview</h2>
        <p class="mt-1 text-sm text-slate-500">Income and expenses are shown in their recorded reporting currency.</p>
      </div>
      <div class="flex flex-wrap gap-2">
        <RouterLink to="/income?new=1" class="inline-flex h-9 items-center gap-2 rounded-md border border-slate-300 px-3 text-sm dark:border-slate-700"><ArrowDownLeft :size="15" /> Income</RouterLink>
        <RouterLink to="/expenses?new=1" class="inline-flex h-9 items-center gap-2 rounded-md border border-slate-300 px-3 text-sm dark:border-slate-700"><ArrowUpRight :size="15" /> Expense</RouterLink>
        <RouterLink to="/transactions?new=1&amp;type=transfer" class="inline-flex h-9 items-center gap-2 rounded-md bg-slate-900 px-3 text-sm text-white dark:bg-slate-100 dark:text-slate-950"><Plus :size="15" /> Transfer</RouterLink>
      </div>
    </div>

    <p v-if="error" role="alert" class="rounded-md bg-red-50 px-3 py-2 text-sm text-red-700 dark:bg-red-950 dark:text-red-300">{{ error }}</p>

    <section class="flex flex-wrap items-end gap-3 rounded-lg border border-slate-200 bg-white p-4 dark:border-slate-800 dark:bg-slate-900">
      <label class="text-sm font-medium">Period
        <select v-model="period" class="mt-1 block h-9 rounded-md border border-slate-300 bg-white px-2 dark:border-slate-700 dark:bg-slate-950">
          <option value="today">Today</option><option value="week">This week</option><option value="month">This month</option><option value="quarter">This quarter</option><option value="year">This year</option><option value="all">All time</option><option value="custom">Custom range</option>
        </select>
      </label>
      <template v-if="period === 'custom'">
        <label class="text-sm font-medium">From<input v-model="customStart" type="date" class="mt-1 block h-9 rounded-md border border-slate-300 bg-white px-2 dark:border-slate-700 dark:bg-slate-950" /></label>
        <label class="text-sm font-medium">Through<input v-model="customEnd" type="date" class="mt-1 block h-9 rounded-md border border-slate-300 bg-white px-2 dark:border-slate-700 dark:bg-slate-950" /></label>
      </template>
      <label class="text-sm font-medium">Reporting currency
        <select v-model="currency" class="mt-1 block h-9 rounded-md border border-slate-300 bg-white px-2 dark:border-slate-700 dark:bg-slate-950">
          <option value="USD">USD</option><option value="LRD">LRD</option>
        </select>
      </label>
    </section>

    <p v-if="loading" role="status" class="text-sm text-slate-500">Loading financial overview…</p>
    <template v-else>
      <section class="grid gap-3 sm:grid-cols-2 xl:grid-cols-4">
        <article class="rounded-lg border border-slate-200 bg-white p-4 dark:border-slate-800 dark:bg-slate-900">
          <p class="text-sm text-slate-500">Available balance · {{ currency }}</p>
          <p class="mt-3 text-2xl font-semibold">{{ formatCurrency(balanceTotal, currency) }}</p>
          <p class="mt-1 text-xs text-slate-500">Current balance across active accounts in this currency</p>
        </article>
        <article class="rounded-lg border border-slate-200 bg-white p-4 dark:border-slate-800 dark:bg-slate-900">
          <p class="text-sm text-slate-500">Income · {{ currency }}</p>
          <p class="mt-3 text-2xl font-semibold">{{ formatCurrency(summary?.income ?? 0, currency) }}</p>
        </article>
        <article class="rounded-lg border border-slate-200 bg-white p-4 dark:border-slate-800 dark:bg-slate-900">
          <p class="text-sm text-slate-500">Expenses · {{ currency }}</p>
          <p class="mt-3 text-2xl font-semibold">{{ formatCurrency(summary?.expenses ?? 0, currency) }}</p>
        </article>
        <article class="rounded-lg border border-slate-200 bg-white p-4 dark:border-slate-800 dark:bg-slate-900">
          <p class="text-sm text-slate-500">Net cash flow · {{ currency }}</p>
          <p class="mt-3 text-2xl font-semibold">{{ formatCurrency(summary?.net_cash_flow ?? 0, currency) }}</p>
        </article>
      </section>

      <section class="grid gap-4 xl:grid-cols-2">
        <article class="rounded-lg border border-slate-200 bg-white dark:border-slate-800 dark:bg-slate-900">
          <div class="flex items-center justify-between border-b border-slate-200 p-4 dark:border-slate-800">
            <div class="flex items-center gap-2"><Wallet :size="17" /><h3 class="font-semibold">Accounts</h3></div>
            <RouterLink to="/wallets" class="text-sm underline">Manage</RouterLink>
          </div>
          <ul v-if="activeAccounts.length" class="divide-y divide-slate-100 dark:divide-slate-800">
            <li v-for="account in activeAccounts" :key="account.account_id" class="flex justify-between gap-3 px-4 py-3 text-sm">
              <span class="truncate">{{ account.name }}</span>
              <span class="whitespace-nowrap font-medium tabular-nums">{{ formatCurrency(account.current_balance, account.currency) }}</span>
            </li>
          </ul>
          <p v-else class="p-5 text-sm text-slate-500">No accounts have been added. <RouterLink to="/wallets?new=1" class="underline">Create one</RouterLink></p>
        </article>

        <article class="overflow-hidden rounded-lg border border-slate-200 bg-white dark:border-slate-800 dark:bg-slate-900">
          <div class="flex items-center justify-between border-b border-slate-200 p-4 dark:border-slate-800">
            <h3 class="font-semibold">Recent transactions</h3>
            <RouterLink to="/transactions" class="text-sm underline">See all</RouterLink>
          </div>
          <ul v-if="recentTransactions.length" class="divide-y divide-slate-100 dark:divide-slate-800">
            <li v-for="entry in recentTransactions" :key="entry.id" class="flex items-center justify-between gap-3 px-4 py-3 text-sm">
              <span class="min-w-0"><strong class="block truncate font-medium">{{ entry.title }}</strong><small class="text-slate-500">{{ entry.transaction_date }} · {{ entry.category || entry.transaction_type }}</small></span>
              <span class="whitespace-nowrap font-medium tabular-nums">{{ rowAmount(entry) }}</span>
            </li>
          </ul>
          <p v-else class="p-5 text-sm text-slate-500">No transactions recorded yet.</p>
        </article>
      </section>
    </template>
  </div>
</template>
