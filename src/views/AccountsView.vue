<script setup lang="ts">
import { computed, onMounted, reactive, ref } from 'vue'
import { useRoute } from 'vue-router'
import { Plus, X } from '@lucide/vue'
import { supabase } from '../lib/supabase'
import { accountTypes, type AccountType, type Currency, type FinancialAccount } from '../lib/finance'
import { getErrorMessage } from '../lib/errors'
import { formatCurrency } from '../lib/format'
import { useAuthStore } from '../stores/auth'

const route = useRoute()
const auth = useAuthStore()
const accounts = ref<FinancialAccount[]>([])
const loading = ref(true)
const saving = ref(false)
const formOpen = ref(false)
const editingId = ref<string | null>(null)
const error = ref('')
const message = ref('')
const showArchived = ref(false)
const form = reactive({
  name: '',
  account_type: 'cash' as AccountType,
  currency: 'USD' as Currency,
  opening_balance: '0',
  notes: '',
})

const visibleAccounts = computed(() => accounts.value.filter((account) =>
  showArchived.value || !account.is_archived,
))

const accountTotals = computed(() => {
  const totals: Partial<Record<Currency, number>> = {}
  for (const account of accounts.value) {
    if (account.is_archived) continue
    totals[account.currency] = (totals[account.currency] ?? 0) + Number(account.current_balance ?? 0)
  }
  return totals
})

onMounted(async () => {
  await loadAccounts()
  if (route.query.new === '1') openCreateForm()
})

async function loadAccounts() {
  error.value = ''
  loading.value = true
  if (!supabase || !auth.user) {
    error.value = 'Sign in with Supabase configured to view accounts.'
    loading.value = false
    return
  }
  try {
    const { data, error: queryError } = await supabase
      .from('financial_account_balances')
      .select('account_id, name, account_type, currency, notes, current_balance, is_archived')
      .order('name')
    if (queryError) throw queryError
    accounts.value = (data ?? []).map((account) => ({
      id: account.account_id,
      name: account.name,
      account_type: account.account_type,
      currency: account.currency,
      notes: account.notes,
      current_balance: account.current_balance,
      is_archived: account.is_archived,
    }))
  } catch (caught) {
    error.value = getErrorMessage(caught, 'Could not load accounts.')
  } finally {
    loading.value = false
  }
}

function resetForm() {
  editingId.value = null
  form.name = ''
  form.account_type = 'cash'
  form.currency = 'USD'
  form.opening_balance = '0'
  form.notes = ''
}

function openCreateForm() {
  resetForm()
  formOpen.value = true
  message.value = ''
}

function editAccount(account: FinancialAccount) {
  editingId.value = account.id
  form.name = account.name
  form.account_type = account.account_type
  form.currency = account.currency
  form.opening_balance = ''
  form.notes = ''
  formOpen.value = true
  message.value = ''
}

async function saveAccount() {
  error.value = ''
  message.value = ''
  if (!supabase || !auth.user) {
    error.value = 'Sign in to save an account.'
    return
  }
  const openingBalance = Number(form.opening_balance)
  if (!Number.isFinite(openingBalance)) {
    error.value = 'Enter a valid opening balance.'
    return
  }
  saving.value = true
  const isEditing = Boolean(editingId.value)
  try {
    const values = {
      user_id: auth.user.id,
      name: form.name.trim(),
      account_type: form.account_type,
      currency: form.currency,
      notes: form.notes.trim() || null,
    }
    const result = editingId.value
      ? await supabase.from('financial_accounts').update(values)
        .eq('id', editingId.value).eq('user_id', auth.user.id)
      : await supabase.from('financial_accounts').insert({ ...values, opening_balance: openingBalance })
    if (result.error) throw result.error
    formOpen.value = false
    resetForm()
    message.value = isEditing ? 'Account updated.' : 'Account created.'
    await loadAccounts()
  } catch (caught) {
    error.value = getErrorMessage(caught, 'Could not save account.')
  } finally {
    saving.value = false
  }
}

async function toggleArchived(account: FinancialAccount) {
  if (!supabase || !auth.user) return
  error.value = ''
  message.value = ''
  const action = account.is_archived ? 'restore' : 'archive'
  if (!window.confirm(`${action === 'archive' ? 'Archive' : 'Restore'} "${account.name}"?`)) return
  try {
    const { error: updateError } = await supabase.from('financial_accounts')
      .update({ is_archived: !account.is_archived })
      .eq('id', account.id).eq('user_id', auth.user.id)
    if (updateError) throw updateError
    message.value = `Account ${action === 'archive' ? 'archived' : 'restored'}.`
    await loadAccounts()
  } catch (caught) {
    error.value = getErrorMessage(caught, 'Could not update account.')
  }
}

function typeLabel(value: string) {
  return accountTypes.find((type) => type.value === value)?.label ?? value
}
</script>

<template>
  <div class="space-y-5">
    <div class="flex flex-wrap items-end justify-between gap-3">
      <div>
        <p class="text-sm text-slate-500">Personal finance</p>
        <h2 class="mt-1 text-2xl font-semibold">Wallets & accounts</h2>
        <p class="mt-1 text-sm text-slate-500">Balances include recorded income, expenses, and transfers.</p>
      </div>
      <button class="inline-flex h-10 items-center gap-2 rounded-md bg-slate-900 px-4 text-sm font-medium text-white dark:bg-slate-100 dark:text-slate-950" @click="openCreateForm">
        <Plus :size="16" /> Add account
      </button>
    </div>

    <div class="grid gap-3 sm:grid-cols-2">
      <article v-for="currency in ['USD', 'LRD'] as const" :key="currency" class="rounded-lg border border-slate-200 bg-white p-4 dark:border-slate-800 dark:bg-slate-900">
        <p class="text-sm text-slate-500">Available {{ currency }}</p>
        <p class="mt-2 text-2xl font-semibold">{{ formatCurrency(accountTotals[currency] ?? 0, currency) }}</p>
      </article>
    </div>

    <p v-if="error" role="alert" class="rounded-md bg-red-50 px-3 py-2 text-sm text-red-700 dark:bg-red-950 dark:text-red-300">{{ error }}</p>
    <p v-if="message" role="status" class="text-sm text-emerald-700 dark:text-emerald-400">{{ message }}</p>

    <section v-if="formOpen" class="rounded-lg border border-slate-200 bg-white p-5 dark:border-slate-800 dark:bg-slate-900">
      <div class="flex items-center justify-between">
        <h3 class="font-semibold">{{ editingId ? 'Edit account' : 'Create account' }}</h3>
        <button class="rounded p-1 hover:bg-slate-100 dark:hover:bg-slate-800" aria-label="Close account form" @click="formOpen = false"><X :size="18" /></button>
      </div>
      <form class="mt-4 grid gap-4 sm:grid-cols-2" @submit.prevent="saveAccount">
        <label class="text-sm font-medium sm:col-span-2">Account name
          <input v-model="form.name" required maxlength="100" placeholder="e.g. Main bank account" class="mt-1 h-10 w-full rounded-md border border-slate-300 px-3 dark:border-slate-700 dark:bg-slate-950" />
        </label>
        <label class="text-sm font-medium">Account type
          <select v-model="form.account_type" class="mt-1 h-10 w-full rounded-md border border-slate-300 bg-white px-3 dark:border-slate-700 dark:bg-slate-950">
            <option v-for="type in accountTypes" :key="type.value" :value="type.value">{{ type.label }}</option>
          </select>
        </label>
        <label class="text-sm font-medium">Currency
          <select v-model="form.currency" :disabled="Boolean(editingId)" class="mt-1 h-10 w-full rounded-md border border-slate-300 bg-white px-3 disabled:opacity-60 dark:border-slate-700 dark:bg-slate-950">
            <option value="USD">USD</option><option value="LRD">LRD</option>
          </select>
          <small v-if="editingId" class="mt-1 block font-normal text-slate-500">Currency is fixed after transactions are linked.</small>
        </label>
        <label v-if="!editingId" class="text-sm font-medium">Opening balance
          <input v-model="form.opening_balance" type="number" step="0.01" required class="mt-1 h-10 w-full rounded-md border border-slate-300 px-3 dark:border-slate-700 dark:bg-slate-950" />
        </label>
        <p v-else class="self-end text-sm text-slate-500">Opening balance is fixed at creation; use a transaction to adjust the account balance.</p>
        <label class="text-sm font-medium sm:col-span-2">Notes
          <textarea v-model="form.notes" maxlength="1000" rows="2" class="mt-1 w-full rounded-md border border-slate-300 px-3 py-2 dark:border-slate-700 dark:bg-slate-950"></textarea>
        </label>
        <div class="flex gap-2 sm:col-span-2">
          <button :disabled="saving" class="h-10 rounded-md bg-slate-900 px-4 text-sm text-white disabled:opacity-50 dark:bg-slate-100 dark:text-slate-950">{{ saving ? 'Saving…' : editingId ? 'Save changes' : 'Create account' }}</button>
          <button type="button" class="h-10 rounded-md border border-slate-300 px-4 text-sm dark:border-slate-700" @click="formOpen = false">Cancel</button>
        </div>
      </form>
    </section>

    <section class="overflow-hidden rounded-lg border border-slate-200 bg-white dark:border-slate-800 dark:bg-slate-900">
      <div class="flex items-center justify-between border-b border-slate-200 px-4 py-3 dark:border-slate-800">
        <h3 class="font-semibold">Accounts</h3>
        <label class="flex items-center gap-2 text-sm text-slate-500"><input v-model="showArchived" type="checkbox" />Show archived</label>
      </div>
      <p v-if="loading" role="status" class="p-5 text-sm text-slate-500">Loading accounts…</p>
      <div v-else-if="!visibleAccounts.length" class="p-8 text-center">
        <p class="font-medium">No accounts yet</p>
        <p class="mt-1 text-sm text-slate-500">Add a cash wallet, bank account, or mobile money wallet to start recording finances.</p>
      </div>
      <div v-else class="divide-y divide-slate-100 dark:divide-slate-800">
        <article v-for="account in visibleAccounts" :key="account.id" class="flex flex-wrap items-center justify-between gap-4 px-4 py-4">
          <div class="min-w-0">
            <div class="flex items-center gap-2">
              <h4 class="truncate font-medium">{{ account.name }}</h4>
              <span v-if="account.is_archived" class="rounded bg-slate-100 px-2 py-0.5 text-xs text-slate-500 dark:bg-slate-800">Archived</span>
            </div>
            <p class="mt-1 text-sm text-slate-500">{{ typeLabel(account.account_type) }} · {{ account.currency }}</p>
          </div>
          <div class="flex items-center gap-3">
            <p class="font-semibold tabular-nums">{{ formatCurrency(account.current_balance ?? 0, account.currency) }}</p>
            <button class="rounded-md border border-slate-300 px-3 py-1.5 text-sm dark:border-slate-700" @click="editAccount(account)">Edit</button>
            <button class="rounded-md border border-slate-300 px-3 py-1.5 text-sm dark:border-slate-700" @click="toggleArchived(account)">{{ account.is_archived ? 'Restore' : 'Archive' }}</button>
          </div>
        </article>
      </div>
    </section>
  </div>
</template>
