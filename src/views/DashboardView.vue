<script setup lang="ts">
import { computed, onMounted, ref, watch } from 'vue'
import { RouterLink } from 'vue-router'
import { ArrowRight, CircleDollarSign, Clock3, UserRound, Wallet } from '@lucide/vue'
import { supabase } from '../lib/supabase'
import { useAuthStore } from '../stores/auth'
import { getPeriodDates, type Currency } from '../lib/finance'
import { formatCurrency } from '../lib/format'

type Activity = {
  id: string
  action: string
  entity_type: string
  created_at: string
}

type FinancialSummary = {
  reporting_currency: Currency
  income: string | number
  expenses: string | number
  net_cash_flow: string | number
  transaction_count: string | number
}

type AccountBalance = {
  account_id: string
  name: string
  currency: Currency
  current_balance: string | number
  is_archived: boolean
}

const auth = useAuthStore()
const loading = ref(true)
const financialLoading = ref(true)
const error = ref('')
const displayName = ref('')
const activity = ref<Activity[]>([])
const period = ref('month')
const customStart = ref('')
const customEnd = ref('')
const summaries = ref<FinancialSummary[]>([])
const accountBalances = ref<AccountBalance[]>([])
const currentDate = new Intl.DateTimeFormat('en', {
  dateStyle: 'full',
  timeZone: 'Africa/Monrovia',
}).format(new Date())

const greetingName = computed(() =>
  displayName.value || String(auth.user?.user_metadata?.display_name ?? '') || 'there',
)

const periodRange = computed(() => getPeriodDates(period.value, customStart.value, customEnd.value))

const availableBalances = computed(() => {
  const totals: Record<Currency, number> = { USD: 0, LRD: 0 }
  for (const account of accountBalances.value) {
    if (!account.is_archived) totals[account.currency] += Number(account.current_balance)
  }
  return totals
})

onMounted(loadDashboard)
watch([period, customStart, customEnd], loadFinancials)

async function loadDashboard() {
  loading.value = true
  error.value = ''
  if (!supabase || !auth.user) {
    error.value = 'Sign in to load your personal dashboard.'
    loading.value = false
    financialLoading.value = false
    return
  }
  try {
    const [profileResult, activityResult] = await Promise.all([
      supabase.from('profiles').select('display_name').eq('id', auth.user.id).maybeSingle(),
      supabase.from('audit_logs').select('id, action, entity_type, created_at')
        .eq('user_id', auth.user.id).order('created_at', { ascending: false }).limit(8),
    ])
    if (profileResult.error) throw profileResult.error
    if (activityResult.error) throw activityResult.error
    displayName.value = profileResult.data?.display_name ?? ''
    activity.value = activityResult.data ?? []
    await loadFinancials()
  } catch (caught) {
    error.value = caught instanceof Error ? caught.message : 'Could not load dashboard records.'
    financialLoading.value = false
  } finally {
    loading.value = false
  }
}

async function loadFinancials() {
  if (!supabase || !auth.user) {
    financialLoading.value = false
    return
  }
  financialLoading.value = true
  summaries.value = []
  try {
    if (periodRange.value.start && periodRange.value.end && periodRange.value.start > periodRange.value.end) {
      summaries.value = []
      error.value = 'The custom range start must be on or before its end.'
      return
    }
    const [{ data: summaryData, error: summaryError }, { data: balancesData, error: balancesError }] = await Promise.all([
      supabase.rpc('get_financial_summary', {
        p_start: periodRange.value.start,
        p_end: periodRange.value.end,
      }),
      supabase.from('financial_account_balances')
        .select('account_id, name, currency, current_balance, is_archived')
        .order('name'),
    ])
    if (summaryError) throw summaryError
    if (balancesError) throw balancesError
    summaries.value = summaryData ?? []
    accountBalances.value = balancesData ?? []
  } catch (caught) {
    error.value = caught instanceof Error ? caught.message : 'Could not load financial totals.'
  } finally {
    financialLoading.value = false
  }
}

function formatActivityDate(value: string) {
  return new Intl.DateTimeFormat(undefined, { dateStyle: 'medium', timeStyle: 'short' }).format(new Date(value))
}
</script>

<template>
  <div class="space-y-6">
    <div class="flex flex-wrap items-end justify-between gap-3">
      <div>
        <p class="text-sm text-slate-500">{{ currentDate }}</p>
        <h2 class="mt-1 text-2xl font-semibold">Welcome, {{ greetingName }}</h2>
        <p class="mt-1 text-sm text-slate-500">Your personal command center.</p>
      </div>
      <button :disabled="loading || financialLoading" class="h-9 rounded-md border border-slate-200 px-3 text-sm hover:bg-white disabled:opacity-50 dark:border-slate-700 dark:hover:bg-slate-900" @click="loadDashboard">
        Refresh dashboard
      </button>
    </div>

    <p v-if="error" role="alert" class="rounded-md bg-red-50 px-3 py-2 text-sm text-red-700 dark:bg-red-950 dark:text-red-300">{{ error }}</p>

    <div class="grid gap-4 lg:grid-cols-2">
      <article class="rounded-lg border border-slate-200 bg-white p-5 dark:border-slate-800 dark:bg-slate-900">
        <div class="flex items-center gap-2">
          <CircleDollarSign :size="18" class="text-slate-500" />
          <h3 class="font-semibold">Financial overview</h3>
        </div>
        <div class="mt-4 flex flex-wrap items-center gap-2">
          <label class="sr-only" for="dashboard-period">Financial period</label>
          <select id="dashboard-period" v-model="period" class="h-9 rounded-md border border-slate-200 bg-white px-2 text-sm dark:border-slate-700 dark:bg-slate-950">
            <option value="today">Today</option><option value="week">This week</option><option value="month">This month</option><option value="quarter">This quarter</option><option value="year">This year</option><option value="all">All time</option><option value="custom">Custom</option>
          </select>
          <template v-if="period === 'custom'">
            <input v-model="customStart" type="date" aria-label="Custom start date" class="h-9 rounded-md border border-slate-200 bg-white px-2 text-sm dark:border-slate-700 dark:bg-slate-950" />
            <input v-model="customEnd" type="date" aria-label="Custom end date" class="h-9 rounded-md border border-slate-200 bg-white px-2 text-sm dark:border-slate-700 dark:bg-slate-950" />
          </template>
        </div>
        <p v-if="financialLoading" role="status" class="mt-4 text-sm text-slate-500">Loading financial totals…</p>
        <div v-else class="mt-4 space-y-4">
          <div class="grid gap-3 sm:grid-cols-3">
            <div v-for="summary in summaries" :key="summary.reporting_currency" class="rounded-md bg-slate-50 p-3 dark:bg-slate-950">
              <p class="text-xs font-medium text-slate-500">{{ summary.reporting_currency }} · {{ period === 'all' ? 'All time' : period }}</p>
              <p class="mt-2 text-sm">Income <strong class="float-right">{{ formatCurrency(summary.income, summary.reporting_currency) }}</strong></p>
              <p class="mt-1 text-sm">Expenses <strong class="float-right">{{ formatCurrency(summary.expenses, summary.reporting_currency) }}</strong></p>
              <p class="mt-2 border-t border-slate-200 pt-2 text-sm dark:border-slate-800">Net <strong class="float-right">{{ formatCurrency(summary.net_cash_flow, summary.reporting_currency) }}</strong></p>
            </div>
            <p v-if="!summaries.length" class="text-sm text-slate-500">No income or expense transactions for this period.</p>
          </div>
          <div>
            <div class="flex items-center gap-2 text-sm font-medium"><Wallet :size="16" /> Available account balances</div>
            <div class="mt-2 flex flex-wrap gap-2">
              <span v-for="currency in ['USD', 'LRD'] as const" :key="currency" class="rounded-md border border-slate-200 px-3 py-1.5 text-sm dark:border-slate-700">{{ formatCurrency(availableBalances[currency], currency) }}</span>
            </div>
          </div>
        </div>
        <RouterLink to="/transactions" class="mt-4 inline-flex items-center gap-1 text-sm font-medium underline">
          View transactions <ArrowRight :size="14" />
        </RouterLink>
      </article>
      <article class="rounded-lg border border-slate-200 bg-white p-5 dark:border-slate-800 dark:bg-slate-900">
        <div class="flex items-center gap-2">
          <UserRound :size="18" class="text-slate-500" />
          <h3 class="font-semibold">Profile setup</h3>
        </div>
        <p class="mt-3 text-sm text-slate-500">Set your display name, time zone, and reporting currency.</p>
        <RouterLink to="/profile" class="mt-4 inline-flex items-center gap-1 text-sm font-medium underline">
          Manage profile <ArrowRight :size="14" />
        </RouterLink>
      </article>
    </div>

    <article class="rounded-lg border border-slate-200 bg-white p-5 dark:border-slate-800 dark:bg-slate-900">
      <div class="flex items-center gap-2">
        <Clock3 :size="18" class="text-slate-500" />
        <h3 class="font-semibold">Recent activity</h3>
      </div>
      <p v-if="loading" role="status" class="mt-4 text-sm text-slate-500">Loading activity…</p>
      <ul v-else-if="activity.length" class="mt-4 divide-y divide-slate-100 dark:divide-slate-800">
        <li v-for="item in activity" :key="item.id" class="flex flex-wrap justify-between gap-2 py-3 text-sm">
          <span>{{ item.action }} · {{ item.entity_type }}</span>
          <time class="text-slate-500" :datetime="item.created_at">{{ formatActivityDate(item.created_at) }}</time>
        </li>
      </ul>
      <p v-else class="mt-4 text-sm text-slate-500">No recorded activity yet.</p>
    </article>
  </div>
</template>
