<script setup lang="ts">
import { computed, onMounted, reactive, ref } from 'vue'
import { Plus, X } from '@lucide/vue'
import { supabase } from '../lib/supabase'
import { currentLocalDate, type Currency, type FinancialAccount } from '../lib/finance'
import { formatCurrency } from '../lib/format'
import { getErrorMessage } from '../lib/errors'
import { useAuthStore } from '../stores/auth'

type Investment = {
  id: string
  name: string
  asset_type: string
  institution: string | null
  currency: Currency
  purchase_date: string
  status: 'active' | 'sold'
  notes: string | null
  invested_amount: number | string
  current_value: number | string
  valuation_date: string
  unrealized_change: number | string
}

type Valuation = {
  id: string
  investment_id: string
  market_value: number | string
  valued_on: string
  notes: string | null
}

const auth = useAuthStore()
const positions = ref<Investment[]>([])
const accounts = ref<FinancialAccount[]>([])
const valuations = ref<Valuation[]>([])
const loading = ref(true)
const saving = ref(false)
const formOpen = ref(false)
const movementFor = ref<Investment | null>(null)
const valuationFor = ref<Investment | null>(null)
const editing = ref<Investment | null>(null)
const error = ref('')
const message = ref('')
const form = reactive({
  name: '',
  asset_type: 'Other',
  institution: '',
  account_id: '',
  initial_amount: '',
  initial_market_value: '',
  purchase_date: currentLocalDate(),
  reporting_currency: 'USD' as Currency,
  exchange_rate: '1',
  notes: '',
  status: 'active' as Investment['status'],
})
const movement = reactive({
  account_id: '',
  movement_type: 'investment_contribution' as 'investment_contribution' | 'investment_withdrawal',
  amount: '',
  moved_on: currentLocalDate(),
  reporting_currency: 'USD' as Currency,
  exchange_rate: '1',
  notes: '',
})
const valuation = reactive({
  market_value: '',
  valued_on: currentLocalDate(),
  notes: '',
})

const selectedFundingAccount = computed(() => accounts.value.find((account) => account.id === form.account_id))
const movementAccounts = computed(() => accounts.value.filter((account) =>
  !account.is_archived && account.currency === movementFor.value?.currency,
))

function updateInitialExchangeRate() {
  const currency = selectedFundingAccount.value?.currency
  form.exchange_rate = currency && form.reporting_currency === currency ? '1' : ''
}

function updateMovementExchangeRate() {
  movement.exchange_rate = movementFor.value?.currency === movement.reporting_currency ? '1' : ''
}

onMounted(loadData)

async function loadData() {
  loading.value = true
  error.value = ''
  if (!supabase || !auth.user) {
    error.value = 'Sign in with Supabase configured to manage investments.'
    loading.value = false
    return
  }
  try {
    const [positionsResult, accountsResult, valuationsResult] = await Promise.all([
      supabase.from('investment_position_summary')
        .select('id, name, asset_type, institution, currency, purchase_date, status, notes, invested_amount, current_value, valuation_date, unrealized_change')
        .order('status').order('name'),
      supabase.from('financial_account_balances')
        .select('account_id, name, account_type, currency, current_balance, is_archived')
        .eq('is_archived', false).order('name'),
      supabase.from('investment_valuations')
        .select('id, investment_id, market_value, valued_on, notes')
        .order('valued_on', { ascending: false }).order('created_at', { ascending: false }),
    ])
    if (positionsResult.error) throw positionsResult.error
    if (accountsResult.error) throw accountsResult.error
    if (valuationsResult.error) throw valuationsResult.error
    positions.value = positionsResult.data ?? []
    accounts.value = (accountsResult.data ?? []).map((account) => ({
      id: account.account_id,
      name: account.name,
      account_type: account.account_type,
      currency: account.currency,
      current_balance: account.current_balance,
      is_archived: account.is_archived,
    }))
    valuations.value = valuationsResult.data ?? []
  } catch (caught) {
    error.value = getErrorMessage(caught, 'Could not load investments.')
  } finally {
    loading.value = false
  }
}

function resetForm() {
  editing.value = null
  form.name = ''
  form.asset_type = 'Other'
  form.institution = ''
  const fundingAccount = accounts.value.find((account) => !account.is_archived)
  form.account_id = fundingAccount?.id ?? ''
  form.initial_amount = ''
  form.initial_market_value = ''
  form.purchase_date = currentLocalDate()
  form.reporting_currency = fundingAccount?.currency ?? 'USD'
  form.exchange_rate = '1'
  form.notes = ''
  form.status = 'active'
}

function openCreate() {
  resetForm()
  formOpen.value = true
  message.value = ''
}

function editPosition(position: Investment) {
  editing.value = position
  form.name = position.name
  form.asset_type = position.asset_type
  form.institution = position.institution ?? ''
  form.account_id = ''
  form.initial_amount = ''
  form.initial_market_value = ''
  form.purchase_date = position.purchase_date
  form.reporting_currency = position.currency
  form.exchange_rate = '1'
  form.notes = position.notes ?? ''
  form.status = position.status
  formOpen.value = true
}

async function savePosition() {
  if (!supabase || !auth.user) {
    error.value = 'Sign in to save this investment.'
    return
  }
  error.value = ''
  message.value = ''
  saving.value = true
  try {
    if (editing.value) {
      const { error: updateError } = await supabase.from('investments').update({
        name: form.name.trim(),
        asset_type: form.asset_type.trim(),
        institution: form.institution.trim() || null,
        purchase_date: form.purchase_date,
        notes: form.notes.trim() || null,
      }).eq('id', editing.value.id).eq('user_id', auth.user.id)
      if (updateError) throw updateError
      message.value = 'Investment details updated.'
    } else {
      const initialAmount = Number(form.initial_amount)
      const initialMarketValue = Number(form.initial_market_value)
      const exchangeRate = Number(form.exchange_rate)
      if (!form.account_id || !Number.isFinite(initialAmount) || initialAmount <= 0 ||
          !Number.isFinite(initialMarketValue) || initialMarketValue < 0 ||
          !Number.isFinite(exchangeRate) || exchangeRate <= 0) {
        error.value = 'Choose a funding account and enter valid contribution, market value, and exchange rate.'
        return
      }
      if (!selectedFundingAccount.value) {
        error.value = 'Select an active funding account.'
        return
      }
      const { error: createError } = await supabase.rpc('create_investment_position', {
        p_name: form.name.trim(),
        p_asset_type: form.asset_type.trim(),
        p_institution: form.institution.trim() || null,
        p_currency: selectedFundingAccount.value.currency,
        p_account_id: selectedFundingAccount.value.id,
        p_initial_amount: initialAmount,
        p_initial_market_value: initialMarketValue,
        p_purchase_date: form.purchase_date,
        p_reporting_currency: form.reporting_currency,
        p_exchange_rate: exchangeRate,
        p_notes: form.notes.trim() || null,
      })
      if (createError) throw createError
      message.value = 'Investment created and initial contribution linked to your account.'
    }
    formOpen.value = false
    await loadData()
  } catch (caught) {
    error.value = getErrorMessage(caught, 'Could not save investment.')
  } finally {
    saving.value = false
  }
}

function openMovement(position: Investment) {
  movementFor.value = position
  movement.account_id = movementAccounts.value[0]?.id ?? ''
  movement.movement_type = 'investment_contribution'
  movement.amount = ''
  movement.moved_on = currentLocalDate()
  movement.reporting_currency = position.currency
  movement.exchange_rate = '1'
  movement.notes = ''
}

async function saveMovement() {
  if (!supabase || !auth.user || !movementFor.value) return
  error.value = ''
  const amount = Number(movement.amount)
  const exchangeRate = Number(movement.exchange_rate)
  if (!movement.account_id || !Number.isFinite(amount) || amount <= 0 ||
      !Number.isFinite(exchangeRate) || exchangeRate <= 0) {
    error.value = 'Choose a matching-currency account and enter valid movement and exchange amounts.'
    return
  }
  saving.value = true
  try {
    const { error: rpcError } = await supabase.rpc('record_investment_movement', {
      p_investment_id: movementFor.value.id,
      p_account_id: movement.account_id,
      p_movement_type: movement.movement_type,
      p_amount: amount,
      p_moved_on: movement.moved_on,
      p_reporting_currency: movement.reporting_currency,
      p_exchange_rate: exchangeRate,
      p_notes: movement.notes.trim() || null,
    })
    if (rpcError) throw rpcError
    message.value = movement.movement_type === 'investment_contribution'
      ? 'Contribution recorded and linked to your account.'
      : 'Withdrawal recorded and linked to your account.'
    movementFor.value = null
    await loadData()
  } catch (caught) {
    error.value = getErrorMessage(caught, 'Could not record investment movement.')
  } finally {
    saving.value = false
  }
}

function openValuation(position: Investment) {
  valuationFor.value = position
  valuation.market_value = String(position.current_value)
  valuation.valued_on = currentLocalDate()
  valuation.notes = ''
}

async function saveValuation() {
  if (!supabase || !auth.user || !valuationFor.value) return
  error.value = ''
  const value = Number(valuation.market_value)
  if (!Number.isFinite(value) || value < 0) {
    error.value = 'Market value must be zero or greater.'
    return
  }
  saving.value = true
  try {
    const { error: insertError } = await supabase.from('investment_valuations').insert({
      user_id: auth.user.id,
      investment_id: valuationFor.value.id,
      currency: valuationFor.value.currency,
      market_value: value,
      valued_on: valuation.valued_on,
      notes: valuation.notes.trim() || null,
    })
    if (insertError) throw insertError
    message.value = 'Valuation recorded.'
    valuationFor.value = null
    await loadData()
  } catch (caught) {
    error.value = getErrorMessage(caught, 'Could not record valuation.')
  } finally {
    saving.value = false
  }
}

async function markSold(position: Investment) {
  if (!supabase || !auth.user || Number(position.invested_amount) > 0 ||
      !window.confirm(`Mark "${position.name}" as sold? Record withdrawals first so the cash movements remain in the ledger.`)) return
  error.value = ''
  try {
    const { error: updateError } = await supabase.from('investments')
      .update({ status: 'sold' }).eq('id', position.id).eq('user_id', auth.user.id)
    if (updateError) throw updateError
    message.value = 'Investment marked as sold.'
    await loadData()
  } catch (caught) {
    error.value = getErrorMessage(caught, 'Could not update investment status.')
  }
}

function recentValuations(investmentId: string) {
  return valuations.value.filter((item) => item.investment_id === investmentId).slice(0, 3)
}
</script>

<template>
  <div class="space-y-5">
    <div class="flex flex-wrap items-end justify-between gap-3">
      <div><p class="text-sm text-slate-500">Personal finance</p><h2 class="mt-1 text-2xl font-semibold">Investments</h2><p class="mt-1 text-sm text-slate-500">Market valuations are kept separate from ordinary cash income; cash flows update account balances.</p></div>
      <button class="inline-flex h-10 items-center gap-2 rounded-md bg-slate-900 px-4 text-sm text-white dark:bg-slate-100 dark:text-slate-950" @click="openCreate"><Plus :size="16" /> Add investment</button>
    </div>
    <p v-if="error" role="alert" class="rounded-md bg-red-50 px-3 py-2 text-sm text-red-700 dark:bg-red-950 dark:text-red-300">{{ error }}</p>
    <p v-if="message" role="status" class="text-sm text-emerald-700 dark:text-emerald-400">{{ message }}</p>

    <section v-if="formOpen" class="rounded-lg border border-slate-200 bg-white p-5 dark:border-slate-800 dark:bg-slate-900">
      <div class="flex items-center justify-between"><h3 class="font-semibold">{{ editing ? 'Edit investment' : 'New investment' }}</h3><button aria-label="Close investment form" @click="formOpen = false"><X :size="18" /></button></div>
      <form class="mt-4 grid gap-4 sm:grid-cols-2 lg:grid-cols-3" @submit.prevent="savePosition">
        <label class="text-sm font-medium">Name<input v-model="form.name" required maxlength="160" class="mt-1 h-10 w-full rounded-md border border-slate-300 px-3 dark:border-slate-700 dark:bg-slate-950" /></label>
        <label class="text-sm font-medium">Investment type<input v-model="form.asset_type" required maxlength="80" list="investment-types" class="mt-1 h-10 w-full rounded-md border border-slate-300 px-3 dark:border-slate-700 dark:bg-slate-950" /><datalist id="investment-types"><option>Stocks</option><option>Bonds</option><option>Mutual fund</option><option>Cryptocurrency</option><option>Business ownership</option><option>Other</option></datalist></label>
        <label class="text-sm font-medium">Institution / platform<input v-model="form.institution" maxlength="160" class="mt-1 h-10 w-full rounded-md border border-slate-300 px-3 dark:border-slate-700 dark:bg-slate-950" /></label>
        <template v-if="!editing">
          <label class="text-sm font-medium">Funding account<select v-model="form.account_id" required class="mt-1 h-10 w-full rounded-md border border-slate-300 bg-white px-3 dark:border-slate-700 dark:bg-slate-950" @change="updateInitialExchangeRate"><option value="" disabled>Select account</option><option v-for="account in accounts.filter((item) => !item.is_archived)" :key="account.id" :value="account.id">{{ account.name }} · {{ account.currency }}</option></select></label>
          <label class="text-sm font-medium">Initial contribution ({{ selectedFundingAccount?.currency ?? 'select account' }})<input v-model="form.initial_amount" type="number" min="0.01" step="0.01" required class="mt-1 h-10 w-full rounded-md border border-slate-300 px-3 dark:border-slate-700 dark:bg-slate-950" /></label>
          <label class="text-sm font-medium">Initial market value ({{ selectedFundingAccount?.currency ?? 'select account' }})<input v-model="form.initial_market_value" type="number" min="0" step="0.01" required class="mt-1 h-10 w-full rounded-md border border-slate-300 px-3 dark:border-slate-700 dark:bg-slate-950" /></label>
          <label class="text-sm font-medium">Reporting currency<select v-model="form.reporting_currency" class="mt-1 h-10 w-full rounded-md border border-slate-300 bg-white px-3 dark:border-slate-700 dark:bg-slate-950" @change="updateInitialExchangeRate"><option value="USD">USD</option><option value="LRD">LRD</option></select></label>
          <label class="text-sm font-medium">Exchange rate<input v-model="form.exchange_rate" type="number" min="0.00000001" step="0.00000001" required :disabled="form.reporting_currency === selectedFundingAccount?.currency" class="mt-1 h-10 w-full rounded-md border border-slate-300 px-3 disabled:opacity-60 dark:border-slate-700 dark:bg-slate-950" /></label>
        </template>
        <label class="text-sm font-medium">Purchase date<input v-model="form.purchase_date" type="date" required :max="currentLocalDate()" class="mt-1 h-10 w-full rounded-md border border-slate-300 px-3 dark:border-slate-700 dark:bg-slate-950" /></label>
        <label class="text-sm font-medium sm:col-span-2 lg:col-span-3">Notes<textarea v-model="form.notes" maxlength="2000" rows="2" class="mt-1 w-full rounded-md border border-slate-300 px-3 py-2 dark:border-slate-700 dark:bg-slate-950"></textarea></label>
        <div class="flex gap-2 sm:col-span-2 lg:col-span-3"><button :disabled="saving" class="h-10 rounded-md bg-slate-900 px-4 text-sm text-white disabled:opacity-50 dark:bg-slate-100 dark:text-slate-950">{{ saving ? 'Saving…' : editing ? 'Save changes' : 'Create investment' }}</button><button type="button" class="h-10 rounded-md border border-slate-300 px-4 text-sm dark:border-slate-700" @click="formOpen = false">Cancel</button></div>
      </form>
    </section>

    <section v-if="movementFor" class="rounded-lg border border-slate-200 bg-white p-5 dark:border-slate-800 dark:bg-slate-900">
      <div class="flex items-center justify-between"><h3 class="font-semibold">Investment cash movement · {{ movementFor.name }}</h3><button aria-label="Close investment movement form" @click="movementFor = null"><X :size="18" /></button></div>
      <form class="mt-4 grid gap-4 sm:grid-cols-2 lg:grid-cols-3" @submit.prevent="saveMovement">
        <label class="text-sm font-medium">Movement<select v-model="movement.movement_type" class="mt-1 h-10 w-full rounded-md border border-slate-300 bg-white px-3 dark:border-slate-700 dark:bg-slate-950"><option value="investment_contribution">Contribution</option><option value="investment_withdrawal">Withdrawal</option></select></label>
        <label class="text-sm font-medium">Account<select v-model="movement.account_id" required class="mt-1 h-10 w-full rounded-md border border-slate-300 bg-white px-3 dark:border-slate-700 dark:bg-slate-950"><option value="" disabled>Select account</option><option v-for="account in movementAccounts" :key="account.id" :value="account.id">{{ account.name }}</option></select></label>
        <label class="text-sm font-medium">Amount ({{ movementFor.currency }})<input v-model="movement.amount" type="number" min="0.01" step="0.01" required class="mt-1 h-10 w-full rounded-md border border-slate-300 px-3 dark:border-slate-700 dark:bg-slate-950" /></label>
        <label class="text-sm font-medium">Date<input v-model="movement.moved_on" type="date" required class="mt-1 h-10 w-full rounded-md border border-slate-300 px-3 dark:border-slate-700 dark:bg-slate-950" /></label>
        <label class="text-sm font-medium">Reporting currency<select v-model="movement.reporting_currency" class="mt-1 h-10 w-full rounded-md border border-slate-300 bg-white px-3 dark:border-slate-700 dark:bg-slate-950" @change="updateMovementExchangeRate"><option value="USD">USD</option><option value="LRD">LRD</option></select></label>
        <label class="text-sm font-medium">Exchange rate<input v-model="movement.exchange_rate" type="number" min="0.00000001" step="0.00000001" required :disabled="movement.reporting_currency === movementFor.currency" class="mt-1 h-10 w-full rounded-md border border-slate-300 px-3 disabled:opacity-60 dark:border-slate-700 dark:bg-slate-950" /></label>
        <label class="text-sm font-medium sm:col-span-2 lg:col-span-3">Notes<textarea v-model="movement.notes" maxlength="1000" rows="2" class="mt-1 w-full rounded-md border border-slate-300 px-3 py-2 dark:border-slate-700 dark:bg-slate-950"></textarea></label>
        <button :disabled="saving || !movementAccounts.length" class="h-10 w-fit rounded-md bg-slate-900 px-4 text-sm text-white disabled:opacity-50 dark:bg-slate-100 dark:text-slate-950">{{ saving ? 'Saving…' : 'Record movement' }}</button>
      </form>
      <p v-if="!movementAccounts.length" class="mt-3 text-sm text-amber-700">Create an active {{ movementFor.currency }} account for this movement.</p>
      <p class="mt-2 text-xs text-slate-500">Withdrawals are limited to invested principal. Record realized profits separately as income before closing the position.</p>
    </section>

    <section v-if="valuationFor" class="rounded-lg border border-slate-200 bg-white p-5 dark:border-slate-800 dark:bg-slate-900">
      <div class="flex items-center justify-between"><h3 class="font-semibold">Record valuation · {{ valuationFor.name }}</h3><button aria-label="Close valuation form" @click="valuationFor = null"><X :size="18" /></button></div>
      <form class="mt-4 grid gap-4 sm:grid-cols-2" @submit.prevent="saveValuation">
        <label class="text-sm font-medium">Market value ({{ valuationFor.currency }})<input v-model="valuation.market_value" type="number" min="0" step="0.01" required class="mt-1 h-10 w-full rounded-md border border-slate-300 px-3 dark:border-slate-700 dark:bg-slate-950" /></label>
        <label class="text-sm font-medium">Valued on<input v-model="valuation.valued_on" type="date" required :max="currentLocalDate()" class="mt-1 h-10 w-full rounded-md border border-slate-300 px-3 dark:border-slate-700 dark:bg-slate-950" /></label>
        <label class="text-sm font-medium sm:col-span-2">Notes<textarea v-model="valuation.notes" maxlength="1000" rows="2" class="mt-1 w-full rounded-md border border-slate-300 px-3 py-2 dark:border-slate-700 dark:bg-slate-950"></textarea></label>
        <button :disabled="saving" class="h-10 w-fit rounded-md bg-slate-900 px-4 text-sm text-white disabled:opacity-50 dark:bg-slate-100 dark:text-slate-950">Save valuation</button>
      </form>
    </section>

    <p v-if="loading" role="status" class="text-sm text-slate-500">Loading investments…</p>
    <div v-else-if="!positions.length" class="rounded-lg border border-dashed border-slate-300 bg-white p-8 text-center dark:border-slate-700 dark:bg-slate-900"><p class="font-medium">No investments recorded</p><p class="mt-1 text-sm text-slate-500">Create a position with an initial contribution, then record valuations and cash movements over time.</p></div>
    <section v-else class="grid gap-4 lg:grid-cols-2">
      <article v-for="position in positions" :key="position.id" class="rounded-lg border border-slate-200 bg-white p-5 dark:border-slate-800 dark:bg-slate-900">
        <div class="flex items-start justify-between gap-3"><div><h3 class="font-semibold">{{ position.name }}</h3>        <p class="mt-1 text-sm text-slate-500">{{ position.asset_type }}<span v-if="position.institution"> · {{ position.institution }}</span> · {{ position.status }}</p></div><p class="text-xs text-slate-500">Valued {{ position.valuation_date }}</p></div>
        <div class="mt-5 grid grid-cols-2 gap-3"><div><p class="text-xs text-slate-500">Invested</p><p class="mt-1 font-semibold">{{ formatCurrency(position.invested_amount, position.currency) }}</p></div><div><p class="text-xs text-slate-500">Market value</p><p class="mt-1 font-semibold">{{ formatCurrency(position.current_value, position.currency) }}</p></div></div>
        <p class="mt-3 text-sm" :class="Number(position.unrealized_change) >= 0 ? 'text-emerald-700 dark:text-emerald-400' : 'text-red-600'">Unrealized change {{ formatCurrency(position.unrealized_change, position.currency) }} (not cash income)</p>
        <ul class="mt-3 space-y-1 text-xs text-slate-500"><li v-for="item in recentValuations(position.id)" :key="item.id">{{ item.valued_on }} · {{ formatCurrency(item.market_value, position.currency) }}</li></ul>
        <div class="mt-4 flex flex-wrap gap-3 text-sm"><button class="underline" @click="editPosition(position)">Edit details</button><button v-if="position.status === 'active'" class="underline" @click="openValuation(position)">Add valuation</button><button v-if="position.status === 'active'" class="underline" @click="openMovement(position)">Contribution / withdrawal</button><button v-if="position.status === 'active' && Number(position.invested_amount) === 0" class="text-red-600 underline" @click="markSold(position)">Mark sold</button></div>
      </article>
    </section>
  </div>
</template>
