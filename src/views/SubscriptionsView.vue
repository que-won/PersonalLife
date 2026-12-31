<script setup lang="ts">
import { computed, onMounted, reactive, ref } from 'vue'
import { Plus, X } from '@lucide/vue'
import { supabase } from '../lib/supabase'
import { currentLocalDate, type Currency, type FinancialAccount } from '../lib/finance'
import { formatCurrency } from '../lib/format'
import { getErrorMessage } from '../lib/errors'
import { useAuthStore } from '../stores/auth'

type Subscription = {
  id: string
  title: string
  vendor: string
  category: string
  amount: number | string
  currency: Currency
  billing_cycle: 'weekly' | 'monthly' | 'quarterly' | 'annual'
  next_renewal: string
  status: 'active' | 'paused' | 'cancelled'
  notes: string | null
}

const auth = useAuthStore()
const subscriptions = ref<Subscription[]>([])
const accounts = ref<FinancialAccount[]>([])
const paidSubscriptionIds = ref(new Set<string>())
const loading = ref(true)
const saving = ref(false)
const formOpen = ref(false)
const paymentFor = ref<Subscription | null>(null)
const editing = ref<Subscription | null>(null)
const error = ref('')
const message = ref('')
const defaultCurrency = ref<Currency>('USD')
const form = reactive({
  title: '',
  vendor: '',
  category: 'Software & Subscriptions',
  amount: '',
  currency: 'USD' as Currency,
  billing_cycle: 'monthly' as Subscription['billing_cycle'],
  next_renewal: currentLocalDate(),
  status: 'active' as Subscription['status'],
  notes: '',
})
const payment = reactive({
  account_id: '',
  paid_on: currentLocalDate(),
  reporting_currency: 'USD' as Currency,
  exchange_rate: '1',
  notes: '',
})

const paymentAccounts = computed(() => accounts.value.filter((account) =>
  !account.is_archived && account.currency === paymentFor.value?.currency,
))

function updatePaymentExchangeRate() {
  if (!paymentFor.value) return
  payment.exchange_rate = payment.reporting_currency === paymentFor.value.currency ? '1' : ''
}

onMounted(loadData)

async function loadData() {
  loading.value = true
  error.value = ''
  if (!supabase || !auth.user) {
    error.value = 'Sign in with Supabase configured to manage subscriptions.'
    loading.value = false
    return
  }
  try {
    const [subscriptionResult, accountResult, paymentsResult, profileResult] = await Promise.all([
      supabase.from('subscriptions').select('id, title, vendor, category, amount, currency, billing_cycle, next_renewal, status, notes')
        .order('status').order('next_renewal'),
      supabase.from('financial_account_balances')
        .select('account_id, name, account_type, currency, current_balance, is_archived').order('name'),
      supabase.from('financial_transactions').select('subscription_id')
        .not('subscription_id', 'is', null),
      supabase.from('profiles').select('default_currency').eq('id', auth.user.id).maybeSingle(),
    ])
    if (subscriptionResult.error) throw subscriptionResult.error
    if (accountResult.error) throw accountResult.error
    if (paymentsResult.error) throw paymentsResult.error
    if (profileResult.error) throw profileResult.error
    subscriptions.value = subscriptionResult.data ?? []
    accounts.value = (accountResult.data ?? []).map((account) => ({
      id: account.account_id,
      name: account.name,
      account_type: account.account_type,
      currency: account.currency,
      current_balance: account.current_balance,
      is_archived: account.is_archived,
    }))
    paidSubscriptionIds.value = new Set((paymentsResult.data ?? []).map((item) => item.subscription_id))
    defaultCurrency.value = profileResult.data?.default_currency ?? 'USD'
  } catch (caught) {
    error.value = getErrorMessage(caught, 'Could not load subscriptions.')
  } finally {
    loading.value = false
  }
}

function resetForm() {
  editing.value = null
  form.title = ''
  form.vendor = ''
  form.category = 'Software & Subscriptions'
  form.amount = ''
  form.currency = 'USD'
  form.billing_cycle = 'monthly'
  form.next_renewal = currentLocalDate()
  form.status = 'active'
  form.notes = ''
}

function openCreate() {
  resetForm()
  formOpen.value = true
}

function editSubscription(subscription: Subscription) {
  editing.value = subscription
  form.title = subscription.title
  form.vendor = subscription.vendor
  form.category = subscription.category
  form.amount = String(subscription.amount)
  form.currency = subscription.currency
  form.billing_cycle = subscription.billing_cycle
  form.next_renewal = subscription.next_renewal
  form.status = subscription.status
  form.notes = subscription.notes ?? ''
  formOpen.value = true
}

async function saveSubscription() {
  if (!supabase || !auth.user) {
    error.value = 'Sign in to save a subscription.'
    return
  }
  error.value = ''
  message.value = ''
  const amount = Number(form.amount)
  if (!Number.isFinite(amount) || amount <= 0) {
    error.value = 'Subscription amount must be greater than zero.'
    return
  }
  saving.value = true
  try {
    const values = {
      user_id: auth.user.id,
      title: form.title.trim(),
      vendor: form.vendor.trim(),
      category: form.category.trim(),
      amount,
      currency: form.currency,
      billing_cycle: form.billing_cycle,
      next_renewal: form.next_renewal,
      status: form.status,
      notes: form.notes.trim() || null,
    }
    const result = editing.value
      ? await supabase.from('subscriptions').update(values).eq('id', editing.value.id).eq('user_id', auth.user.id)
      : await supabase.from('subscriptions').insert(values)
    if (result.error) throw result.error
    const wasEditing = Boolean(editing.value)
    formOpen.value = false
    resetForm()
    message.value = wasEditing ? 'Subscription updated.' : 'Subscription tracked.'
    await loadData()
  } catch (caught) {
    error.value = getErrorMessage(caught, 'Could not save subscription.')
  } finally {
    saving.value = false
  }
}

function openPayment(subscription: Subscription) {
  paymentFor.value = subscription
  payment.account_id = paymentAccounts.value[0]?.id ?? ''
  payment.paid_on = currentLocalDate()
  payment.reporting_currency = defaultCurrency.value
  payment.exchange_rate = defaultCurrency.value === subscription.currency ? '1' : ''
  payment.notes = ''
  error.value = ''
}

async function recordPayment() {
  if (!supabase || !auth.user || !paymentFor.value) return
  error.value = ''
  const rate = Number(payment.exchange_rate)
  if (!payment.account_id || !Number.isFinite(rate) || rate <= 0) {
    error.value = 'Select a matching-currency account and enter a valid reporting exchange rate.'
    return
  }
  saving.value = true
  try {
    const { error: rpcError } = await supabase.rpc('record_subscription_payment', {
      p_subscription_id: paymentFor.value.id,
      p_account_id: payment.account_id,
      p_paid_on: payment.paid_on,
      p_reporting_currency: payment.reporting_currency,
      p_exchange_rate: rate,
      p_notes: payment.notes.trim() || null,
    })
    if (rpcError) throw rpcError
    message.value = 'Subscription payment recorded as an expense.'
    paymentFor.value = null
    await loadData()
  } catch (caught) {
    error.value = getErrorMessage(caught, 'Could not record subscription payment.')
  } finally {
    saving.value = false
  }
}

async function deleteSubscription(subscription: Subscription) {
  if (!supabase || !auth.user || paidSubscriptionIds.value.has(subscription.id) ||
      !window.confirm(`Delete "${subscription.title}"?`)) return
  error.value = ''
  try {
    const { error: deleteError } = await supabase.from('subscriptions').delete()
      .eq('id', subscription.id).eq('user_id', auth.user.id)
    if (deleteError) throw deleteError
    message.value = 'Subscription deleted.'
    await loadData()
  } catch (caught) {
    error.value = getErrorMessage(caught, 'Could not delete subscription.')
  }
}

function daysUntil(value: string) {
  const due = new Date(`${value}T00:00:00Z`).getTime()
  const today = new Date(`${currentLocalDate()}T00:00:00Z`).getTime()
  return Math.round((due - today) / 86_400_000)
}
</script>

<template>
  <div class="space-y-5">
    <div class="flex flex-wrap items-end justify-between gap-3">
      <div><p class="text-sm text-slate-500">Personal finance</p><h2 class="mt-1 text-2xl font-semibold">Subscriptions</h2><p class="mt-1 text-sm text-slate-500">Marking a renewal paid creates one linked expense and advances its renewal date atomically.</p></div>
      <button class="inline-flex h-10 items-center gap-2 rounded-md bg-slate-900 px-4 text-sm text-white dark:bg-slate-100 dark:text-slate-950" @click="openCreate"><Plus :size="16" /> Track subscription</button>
    </div>
    <p v-if="error" role="alert" class="rounded-md bg-red-50 px-3 py-2 text-sm text-red-700 dark:bg-red-950 dark:text-red-300">{{ error }}</p>
    <p v-if="message" role="status" class="text-sm text-emerald-700 dark:text-emerald-400">{{ message }}</p>

    <section v-if="formOpen" class="rounded-lg border border-slate-200 bg-white p-5 dark:border-slate-800 dark:bg-slate-900">
      <div class="flex items-center justify-between"><h3 class="font-semibold">{{ editing ? 'Edit subscription' : 'New subscription' }}</h3><button aria-label="Close subscription form" @click="formOpen = false"><X :size="18" /></button></div>
      <form class="mt-4 grid gap-4 sm:grid-cols-2 lg:grid-cols-3" @submit.prevent="saveSubscription">
        <label class="text-sm font-medium">Name<input v-model="form.title" required maxlength="160" placeholder="Cloud storage" class="mt-1 h-10 w-full rounded-md border border-slate-300 px-3 dark:border-slate-700 dark:bg-slate-950" /></label>
        <label class="text-sm font-medium">Provider<input v-model="form.vendor" required maxlength="160" placeholder="Provider or merchant" class="mt-1 h-10 w-full rounded-md border border-slate-300 px-3 dark:border-slate-700 dark:bg-slate-950" /></label>
        <label class="text-sm font-medium">Expense category<input v-model="form.category" required maxlength="100" list="subscription-category-list" class="mt-1 h-10 w-full rounded-md border border-slate-300 px-3 dark:border-slate-700 dark:bg-slate-950" /><datalist id="subscription-category-list"><option>Software & Subscriptions</option><option>Internet & Communication</option><option>Entertainment</option><option>Other</option></datalist></label>
        <label class="text-sm font-medium">Cost<input v-model="form.amount" type="number" min="0.01" step="0.01" required class="mt-1 h-10 w-full rounded-md border border-slate-300 px-3 dark:border-slate-700 dark:bg-slate-950" /></label>
        <label class="text-sm font-medium">Currency<select v-model="form.currency" :disabled="Boolean(editing && paidSubscriptionIds.has(editing.id))" class="mt-1 h-10 w-full rounded-md border border-slate-300 bg-white px-3 disabled:opacity-60 dark:border-slate-700 dark:bg-slate-950"><option value="USD">USD</option><option value="LRD">LRD</option></select></label>
        <label class="text-sm font-medium">Billing cycle<select v-model="form.billing_cycle" class="mt-1 h-10 w-full rounded-md border border-slate-300 bg-white px-3 dark:border-slate-700 dark:bg-slate-950"><option value="weekly">Weekly</option><option value="monthly">Monthly</option><option value="quarterly">Quarterly</option><option value="annual">Annual</option></select></label>
        <label class="text-sm font-medium">Next renewal<input v-model="form.next_renewal" type="date" required class="mt-1 h-10 w-full rounded-md border border-slate-300 px-3 dark:border-slate-700 dark:bg-slate-950" /></label>
        <label class="text-sm font-medium">Status<select v-model="form.status" class="mt-1 h-10 w-full rounded-md border border-slate-300 bg-white px-3 dark:border-slate-700 dark:bg-slate-950"><option value="active">Active</option><option value="paused">Paused</option><option value="cancelled">Cancelled</option></select></label>
        <label class="text-sm font-medium sm:col-span-2 lg:col-span-3">Notes<textarea v-model="form.notes" maxlength="2000" rows="2" class="mt-1 w-full rounded-md border border-slate-300 px-3 py-2 dark:border-slate-700 dark:bg-slate-950"></textarea></label>
        <p v-if="editing && paidSubscriptionIds.has(editing.id)" class="text-xs text-slate-500 sm:col-span-2 lg:col-span-3">Currency cannot be changed after a payment has been linked.</p>
        <div class="flex gap-2 sm:col-span-2 lg:col-span-3"><button :disabled="saving" class="h-10 rounded-md bg-slate-900 px-4 text-sm text-white disabled:opacity-50 dark:bg-slate-100 dark:text-slate-950">{{ saving ? 'Saving…' : editing ? 'Save changes' : 'Track subscription' }}</button><button type="button" class="h-10 rounded-md border border-slate-300 px-4 text-sm dark:border-slate-700" @click="formOpen = false">Cancel</button></div>
      </form>
    </section>

    <section v-if="paymentFor" class="rounded-lg border border-slate-200 bg-white p-5 dark:border-slate-800 dark:bg-slate-900">
      <div class="flex items-center justify-between"><h3 class="font-semibold">Record renewal · {{ paymentFor.title }}</h3><button aria-label="Close renewal form" @click="paymentFor = null"><X :size="18" /></button></div>
      <p class="mt-1 text-sm text-slate-500">{{ formatCurrency(paymentFor.amount, paymentFor.currency) }} to {{ paymentFor.vendor }}</p>
      <form class="mt-4 grid gap-4 sm:grid-cols-2 lg:grid-cols-3" @submit.prevent="recordPayment">
        <label class="text-sm font-medium">Payment account<select v-model="payment.account_id" required class="mt-1 h-10 w-full rounded-md border border-slate-300 bg-white px-3 dark:border-slate-700 dark:bg-slate-950"><option value="" disabled>Select account</option><option v-for="account in paymentAccounts" :key="account.id" :value="account.id">{{ account.name }}</option></select></label>
        <label class="text-sm font-medium">Paid on<input v-model="payment.paid_on" type="date" required :max="currentLocalDate()" class="mt-1 h-10 w-full rounded-md border border-slate-300 px-3 dark:border-slate-700 dark:bg-slate-950" /></label>
        <label class="text-sm font-medium">Reporting currency<select v-model="payment.reporting_currency" class="mt-1 h-10 w-full rounded-md border border-slate-300 bg-white px-3 dark:border-slate-700 dark:bg-slate-950" @change="updatePaymentExchangeRate"><option value="USD">USD</option><option value="LRD">LRD</option></select></label>
        <label class="text-sm font-medium">Exchange rate<input v-model="payment.exchange_rate" type="number" min="0.00000001" step="0.00000001" required :disabled="payment.reporting_currency === paymentFor.currency" class="mt-1 h-10 w-full rounded-md border border-slate-300 px-3 disabled:opacity-60 dark:border-slate-700 dark:bg-slate-950" /></label>
        <label class="text-sm font-medium sm:col-span-2 lg:col-span-3">Notes<textarea v-model="payment.notes" maxlength="1000" rows="2" class="mt-1 w-full rounded-md border border-slate-300 px-3 py-2 dark:border-slate-700 dark:bg-slate-950"></textarea></label>
        <button :disabled="saving || !paymentAccounts.length" class="h-10 w-fit rounded-md bg-slate-900 px-4 text-sm text-white disabled:opacity-50 dark:bg-slate-100 dark:text-slate-950">{{ saving ? 'Recording…' : 'Record payment' }}</button>
      </form>
      <p v-if="!paymentAccounts.length" class="mt-3 text-sm text-amber-700">Create an active {{ paymentFor.currency }} account to record this payment.</p>
    </section>

    <p v-if="loading" role="status" class="text-sm text-slate-500">Loading subscriptions…</p>
    <div v-else-if="!subscriptions.length" class="rounded-lg border border-dashed border-slate-300 bg-white p-8 text-center dark:border-slate-700 dark:bg-slate-900"><p class="font-medium">No subscriptions tracked</p><p class="mt-1 text-sm text-slate-500">Add a renewal to keep its cost, billing cycle, and due date in one place.</p></div>
    <section v-else class="divide-y divide-slate-100 rounded-lg border border-slate-200 bg-white dark:divide-slate-800 dark:border-slate-800 dark:bg-slate-900">
      <article v-for="subscription in subscriptions" :key="subscription.id" class="flex flex-wrap items-center justify-between gap-4 p-4">
        <div class="min-w-[220px] flex-1"><div class="flex items-center gap-2"><h3 class="font-medium">{{ subscription.title }}</h3><span class="rounded bg-slate-100 px-2 py-0.5 text-xs text-slate-500 dark:bg-slate-800">{{ subscription.status }}</span></div><p class="mt-1 text-sm text-slate-500">{{ subscription.vendor }} · {{ subscription.category }} · {{ subscription.billing_cycle }}</p><p class="mt-1 text-sm" :class="daysUntil(subscription.next_renewal) <= 7 && subscription.status === 'active' ? 'font-medium text-amber-700 dark:text-amber-300' : 'text-slate-500'">Renews {{ subscription.next_renewal }}<span v-if="subscription.status === 'active'"> · {{ daysUntil(subscription.next_renewal) < 0 ? 'overdue' : `${daysUntil(subscription.next_renewal)} days` }}</span></p></div>
        <p class="text-lg font-semibold">{{ formatCurrency(subscription.amount, subscription.currency) }}</p>
        <div class="flex gap-3 text-sm"><button v-if="subscription.status === 'active'" class="font-medium underline" @click="openPayment(subscription)">Mark paid</button><button class="underline" @click="editSubscription(subscription)">Edit</button><button v-if="!paidSubscriptionIds.has(subscription.id)" class="text-red-600 underline" @click="deleteSubscription(subscription)">Delete</button></div>
      </article>
    </section>
  </div>
</template>
