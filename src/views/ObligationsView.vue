<script setup lang="ts">
import { computed, onMounted, reactive, ref, watch } from 'vue'
import { useRoute } from 'vue-router'
import { HandCoins, Plus, X } from '@lucide/vue'
import { supabase } from '../lib/supabase'
import { currentLocalDate, type Currency, type FinancialAccount } from '../lib/finance'
import { formatCurrency } from '../lib/format'
import { getErrorMessage } from '../lib/errors'
import { useAuthStore } from '../stores/auth'

type Obligation = {
  id: string
  direction: 'payable' | 'receivable'
  title: string
  counterparty: string
  currency: Currency
  principal: number | string
  interest_rate: number | string
  opened_on: string
  due_date: string | null
  notes: string | null
  amount_repaid: number | string
  outstanding_balance: number | string
  status: 'active' | 'overdue' | 'settled'
}

const route = useRoute()
const auth = useAuthStore()
const records = ref<Obligation[]>([])
const accounts = ref<FinancialAccount[]>([])
const loading = ref(true)
const saving = ref(false)
const formOpen = ref(false)
const paymentFor = ref<Obligation | null>(null)
const editing = ref<Obligation | null>(null)
const error = ref('')
const message = ref('')

const form = reactive({
  direction: 'payable' as Obligation['direction'],
  title: '',
  counterparty: '',
  currency: 'USD' as Currency,
  principal: '',
  interest_rate: '0',
  opened_on: currentLocalDate(),
  due_date: '',
  notes: '',
})
const payment = reactive({
  account_id: '',
  amount: '',
  paid_on: currentLocalDate(),
  notes: '',
})

const pageDirection = computed(() => route.path === '/receivables' ? 'receivable' : 'payable')
const pageTitle = computed(() => pageDirection.value === 'receivable' ? 'Receivables' : 'Debts & loans')
const visibleRecords = computed(() => records.value.filter((record) => record.direction === pageDirection.value))
const paymentAccounts = computed(() => accounts.value.filter((account) => account.currency === paymentFor.value?.currency))
const hasPayments = computed(() => Number(editing.value?.amount_repaid ?? 0) > 0)

onMounted(loadData)
watch(() => route.path, () => {
  form.direction = pageDirection.value
  formOpen.value = false
  paymentFor.value = null
})

async function loadData() {
  loading.value = true
  error.value = ''
  if (!supabase || !auth.user) {
    error.value = 'Sign in with Supabase configured to manage debts and receivables.'
    loading.value = false
    return
  }
  try {
    const [recordResult, accountResult] = await Promise.all([
      supabase.from('financial_obligation_balances')
        .select('id, direction, title, counterparty, currency, principal, interest_rate, opened_on, due_date, notes, amount_repaid, outstanding_balance, status')
        .order('due_date', { ascending: true }),
      supabase.from('financial_account_balances')
        .select('account_id, name, account_type, currency, current_balance, is_archived')
        .eq('is_archived', false).order('name'),
    ])
    if (recordResult.error) throw recordResult.error
    if (accountResult.error) throw accountResult.error
    records.value = recordResult.data ?? []
    accounts.value = (accountResult.data ?? []).map((account) => ({
      id: account.account_id,
      name: account.name,
      account_type: account.account_type,
      currency: account.currency,
      current_balance: account.current_balance,
      is_archived: account.is_archived,
    }))
  } catch (caught) {
    error.value = getErrorMessage(caught, 'Could not load obligations.')
  } finally {
    loading.value = false
  }
}

function resetForm() {
  editing.value = null
  form.direction = pageDirection.value
  form.title = ''
  form.counterparty = ''
  form.currency = 'USD'
  form.principal = ''
  form.interest_rate = '0'
  form.opened_on = currentLocalDate()
  form.due_date = ''
  form.notes = ''
}

function openCreate() {
  resetForm()
  formOpen.value = true
  message.value = ''
}

function editRecord(record: Obligation) {
  editing.value = record
  form.direction = record.direction
  form.title = record.title
  form.counterparty = record.counterparty
  form.currency = record.currency
  form.principal = String(record.principal)
  form.interest_rate = String(record.interest_rate)
  form.opened_on = record.opened_on
  form.due_date = record.due_date ?? ''
  form.notes = record.notes ?? ''
  formOpen.value = true
}

async function saveRecord() {
  if (!supabase || !auth.user) {
    error.value = 'Sign in to save this record.'
    return
  }
  error.value = ''
  message.value = ''
  const principal = Number(form.principal)
  const interestRate = Number(form.interest_rate)
  if (!Number.isFinite(principal) || principal <= 0 || !Number.isFinite(interestRate) || interestRate < 0) {
    error.value = 'Enter a positive principal and a non-negative interest rate.'
    return
  }
  saving.value = true
  try {
    const values = {
      user_id: auth.user.id,
      direction: form.direction,
      title: form.title.trim(),
      counterparty: form.counterparty.trim(),
      currency: form.currency,
      principal,
      interest_rate: interestRate,
      opened_on: form.opened_on,
      due_date: form.due_date || null,
      notes: form.notes.trim() || null,
    }
    let result
    if (editing.value && hasPayments.value) {
      result = await supabase.from('financial_obligations').update({
        title: values.title,
        counterparty: values.counterparty,
        interest_rate: values.interest_rate,
        opened_on: values.opened_on,
        due_date: values.due_date,
        notes: values.notes,
      }).eq('id', editing.value.id).eq('user_id', auth.user.id)
    } else if (editing.value) {
      result = await supabase.from('financial_obligations').update(values)
        .eq('id', editing.value.id).eq('user_id', auth.user.id)
    } else {
      result = await supabase.from('financial_obligations').insert(values)
    }
    if (result.error) throw result.error
    const wasEditing = Boolean(editing.value)
    formOpen.value = false
    resetForm()
    message.value = wasEditing ? 'Record updated.' : 'Record created.'
    await loadData()
  } catch (caught) {
    error.value = getErrorMessage(caught, 'Could not save this record.')
  } finally {
    saving.value = false
  }
}

function openPayment(record: Obligation) {
  paymentFor.value = record
  payment.account_id = paymentAccounts.value[0]?.id ?? ''
  payment.amount = String(record.outstanding_balance)
  payment.paid_on = currentLocalDate()
  payment.notes = ''
  error.value = ''
}

async function recordPayment() {
  if (!supabase || !auth.user || !paymentFor.value) return
  error.value = ''
  message.value = ''
  const amount = Number(payment.amount)
  if (!payment.account_id || !Number.isFinite(amount) || amount <= 0 || amount > Number(paymentFor.value.outstanding_balance)) {
    error.value = 'Choose a matching-currency account and enter a payment no greater than the outstanding balance.'
    return
  }
  saving.value = true
  try {
    const { error: rpcError } = await supabase.rpc('record_obligation_payment', {
      p_obligation_id: paymentFor.value.id,
      p_account_id: payment.account_id,
      p_amount: amount,
      p_paid_on: payment.paid_on,
      p_notes: payment.notes.trim() || null,
    })
    if (rpcError) throw rpcError
    message.value = 'Payment recorded and linked to the account ledger.'
    paymentFor.value = null
    await loadData()
  } catch (caught) {
    error.value = getErrorMessage(caught, 'Could not record payment.')
  } finally {
    saving.value = false
  }
}

async function deleteRecord(record: Obligation) {
  if (!supabase || !auth.user || Number(record.amount_repaid) > 0 || !window.confirm(`Delete "${record.title}"?`)) return
  error.value = ''
  try {
    const { error: deleteError } = await supabase.from('financial_obligations').delete()
      .eq('id', record.id).eq('user_id', auth.user.id)
    if (deleteError) throw deleteError
    message.value = 'Record deleted.'
    await loadData()
  } catch (caught) {
    error.value = getErrorMessage(caught, 'Could not delete record.')
  }
}
</script>

<template>
  <div class="space-y-5">
    <div class="flex flex-wrap items-end justify-between gap-3">
      <div><p class="text-sm text-slate-500">Personal finance</p><h2 class="mt-1 text-2xl font-semibold">{{ pageTitle }}</h2><p class="mt-1 text-sm text-slate-500">Payments are recorded in the account ledger and reduce the outstanding balance.</p></div>
      <button class="inline-flex h-10 items-center gap-2 rounded-md bg-slate-900 px-4 text-sm text-white dark:bg-slate-100 dark:text-slate-950" @click="openCreate"><Plus :size="16" /> Add {{ pageDirection === 'payable' ? 'debt' : 'receivable' }}</button>
    </div>
    <p v-if="error" role="alert" class="rounded-md bg-red-50 px-3 py-2 text-sm text-red-700 dark:bg-red-950 dark:text-red-300">{{ error }}</p>
    <p v-if="message" role="status" class="text-sm text-emerald-700 dark:text-emerald-400">{{ message }}</p>

    <section v-if="formOpen" class="rounded-lg border border-slate-200 bg-white p-5 dark:border-slate-800 dark:bg-slate-900">
      <div class="flex items-center justify-between"><h3 class="font-semibold">{{ editing ? 'Edit record' : 'New record' }}</h3><button aria-label="Close record form" @click="formOpen = false"><X :size="18" /></button></div>
      <form class="mt-4 grid gap-4 sm:grid-cols-2 lg:grid-cols-3" @submit.prevent="saveRecord">
        <label class="text-sm font-medium">Title<input v-model="form.title" required maxlength="160" class="mt-1 h-10 w-full rounded-md border border-slate-300 px-3 dark:border-slate-700 dark:bg-slate-950" /></label>
        <label class="text-sm font-medium">Person or institution<input v-model="form.counterparty" required maxlength="160" class="mt-1 h-10 w-full rounded-md border border-slate-300 px-3 dark:border-slate-700 dark:bg-slate-950" /></label>
        <label class="text-sm font-medium">Direction<select v-model="form.direction" :disabled="pageDirection !== 'payable' && pageDirection !== 'receivable' || Boolean(editing)" class="mt-1 h-10 w-full rounded-md border border-slate-300 bg-white px-3 disabled:opacity-60 dark:border-slate-700 dark:bg-slate-950"><option value="payable">I owe</option><option value="receivable">Owed to me</option></select></label>
        <label class="text-sm font-medium">Principal<input v-model="form.principal" type="number" min="0.01" step="0.01" required :disabled="hasPayments" class="mt-1 h-10 w-full rounded-md border border-slate-300 px-3 disabled:opacity-60 dark:border-slate-700 dark:bg-slate-950" /></label>
        <label class="text-sm font-medium">Currency<select v-model="form.currency" :disabled="hasPayments" class="mt-1 h-10 w-full rounded-md border border-slate-300 bg-white px-3 disabled:opacity-60 dark:border-slate-700 dark:bg-slate-950"><option value="USD">USD</option><option value="LRD">LRD</option></select></label>
        <label class="text-sm font-medium">Interest rate (% per year, recorded only)<input v-model="form.interest_rate" type="number" min="0" step="0.0001" class="mt-1 h-10 w-full rounded-md border border-slate-300 px-3 dark:border-slate-700 dark:bg-slate-950" /></label>
        <label class="text-sm font-medium">Opened on<input v-model="form.opened_on" type="date" required class="mt-1 h-10 w-full rounded-md border border-slate-300 px-3 dark:border-slate-700 dark:bg-slate-950" /></label>
        <label class="text-sm font-medium">Due date<input v-model="form.due_date" type="date" class="mt-1 h-10 w-full rounded-md border border-slate-300 px-3 dark:border-slate-700 dark:bg-slate-950" /></label>
        <label class="text-sm font-medium sm:col-span-2 lg:col-span-3">Notes<textarea v-model="form.notes" maxlength="2000" rows="2" class="mt-1 w-full rounded-md border border-slate-300 px-3 py-2 dark:border-slate-700 dark:bg-slate-950"></textarea></label>
        <div v-if="hasPayments" class="text-xs text-slate-500 sm:col-span-2 lg:col-span-3">Direction, principal, and currency cannot change after payments are recorded.</div>
        <div class="flex gap-2 sm:col-span-2 lg:col-span-3"><button :disabled="saving" class="h-10 rounded-md bg-slate-900 px-4 text-sm text-white disabled:opacity-50 dark:bg-slate-100 dark:text-slate-950">{{ saving ? 'Saving…' : editing ? 'Save changes' : 'Create record' }}</button><button type="button" class="h-10 rounded-md border border-slate-300 px-4 text-sm dark:border-slate-700" @click="formOpen = false">Cancel</button></div>
      </form>
    </section>

    <section v-if="paymentFor" class="rounded-lg border border-slate-200 bg-white p-5 dark:border-slate-800 dark:bg-slate-900">
      <div class="flex items-center justify-between"><h3 class="font-semibold">Record payment · {{ paymentFor.title }}</h3><button aria-label="Close payment form" @click="paymentFor = null"><X :size="18" /></button></div>
      <p class="mt-1 text-sm text-slate-500">Outstanding: {{ formatCurrency(paymentFor.outstanding_balance, paymentFor.currency) }}</p>
      <form class="mt-4 grid gap-4 sm:grid-cols-2 lg:grid-cols-3" @submit.prevent="recordPayment">
        <label class="text-sm font-medium">Payment account<select v-model="payment.account_id" required class="mt-1 h-10 w-full rounded-md border border-slate-300 bg-white px-3 dark:border-slate-700 dark:bg-slate-950"><option value="" disabled>Select account</option><option v-for="account in paymentAccounts" :key="account.id" :value="account.id">{{ account.name }}</option></select></label>
        <label class="text-sm font-medium">Amount ({{ paymentFor.currency }})<input v-model="payment.amount" type="number" min="0.01" :max="paymentFor.outstanding_balance" step="0.01" required class="mt-1 h-10 w-full rounded-md border border-slate-300 px-3 dark:border-slate-700 dark:bg-slate-950" /></label>
        <label class="text-sm font-medium">Payment date<input v-model="payment.paid_on" type="date" required :max="currentLocalDate()" class="mt-1 h-10 w-full rounded-md border border-slate-300 px-3 dark:border-slate-700 dark:bg-slate-950" /></label>
        <label class="text-sm font-medium sm:col-span-2 lg:col-span-3">Notes<textarea v-model="payment.notes" maxlength="1000" rows="2" class="mt-1 w-full rounded-md border border-slate-300 px-3 py-2 dark:border-slate-700 dark:bg-slate-950"></textarea></label>
        <button :disabled="saving || !paymentAccounts.length" class="h-10 w-fit rounded-md bg-slate-900 px-4 text-sm text-white disabled:opacity-50 dark:bg-slate-100 dark:text-slate-950">{{ saving ? 'Recording…' : 'Record payment' }}</button>
      </form>
      <p v-if="!paymentAccounts.length" class="mt-3 text-sm text-amber-700">You need an active {{ paymentFor.currency }} account to record this payment.</p>
    </section>

    <p v-if="loading" role="status" class="text-sm text-slate-500">Loading records…</p>
    <div v-else-if="!visibleRecords.length" class="rounded-lg border border-dashed border-slate-300 bg-white p-8 text-center dark:border-slate-700 dark:bg-slate-900"><div class="mx-auto w-fit"><HandCoins :size="24" class="text-slate-400" /></div><p class="mt-2 font-medium">No {{ pageDirection === 'payable' ? 'debts' : 'receivables' }} recorded</p><p class="mt-1 text-sm text-slate-500">Add a record to track its principal, due date, and repayments.</p></div>
    <section v-else class="overflow-hidden rounded-lg border border-slate-200 bg-white dark:border-slate-800 dark:bg-slate-900">
      <div v-for="record in visibleRecords" :key="record.id" class="flex flex-wrap items-center justify-between gap-4 border-b border-slate-100 p-4 last:border-b-0 dark:border-slate-800">
        <div class="min-w-[220px] flex-1"><div class="flex items-center gap-2"><h3 class="font-medium">{{ record.title }}</h3><span class="rounded px-2 py-0.5 text-xs" :class="record.status === 'overdue' ? 'bg-red-100 text-red-700 dark:bg-red-950 dark:text-red-300' : record.status === 'settled' ? 'bg-emerald-100 text-emerald-700 dark:bg-emerald-950 dark:text-emerald-300' : 'bg-slate-100 text-slate-600 dark:bg-slate-800'">{{ record.status }}</span></div><p class="mt-1 text-sm text-slate-500">{{ record.counterparty }}<span v-if="record.due_date"> · Due {{ record.due_date }}</span></p><p class="mt-1 text-xs text-slate-500">Principal {{ formatCurrency(record.principal, record.currency) }} · paid {{ formatCurrency(record.amount_repaid, record.currency) }}</p></div>
        <p class="text-lg font-semibold">{{ formatCurrency(record.outstanding_balance, record.currency) }}<span class="ml-1 text-sm font-normal text-slate-500">outstanding</span></p>
        <div class="flex gap-3 text-sm"><button v-if="record.status !== 'settled'" class="font-medium underline" @click="openPayment(record)">Record payment</button><button class="underline" @click="editRecord(record)">Edit</button><button v-if="Number(record.amount_repaid) === 0" class="text-red-600 underline" @click="deleteRecord(record)">Delete</button></div>
      </div>
    </section>
  </div>
</template>
