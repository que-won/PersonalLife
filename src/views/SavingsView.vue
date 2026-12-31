<script setup lang="ts">
import { computed, onMounted, reactive, ref } from 'vue'
import { RouterLink } from 'vue-router'
import { ArrowRight, Plus, X } from '@lucide/vue'
import { supabase } from '../lib/supabase'
import { getErrorMessage } from '../lib/errors'
import { formatCurrency } from '../lib/format'
import type { Currency, FinancialAccount } from '../lib/finance'
import { useAuthStore } from '../stores/auth'

type SavingsGoal = {
  id: string
  account_id: string
  account_name: string
  title: string
  category: string
  description: string | null
  target_amount: string | number
  current_amount: string | number
  percentage_complete: string | number
  currency: Currency
  target_date: string | null
  status: 'active' | 'paused' | 'completed'
}

const auth = useAuthStore()
const goals = ref<SavingsGoal[]>([])
const accounts = ref<FinancialAccount[]>([])
const loading = ref(true)
const saving = ref(false)
const formOpen = ref(false)
const editingId = ref<string | null>(null)
const error = ref('')
const message = ref('')
const form = reactive({
  account_id: '',
  title: '',
  category: 'Emergency fund',
  description: '',
  target_amount: '',
  target_date: '',
  status: 'active' as SavingsGoal['status'],
})

const usedAccountIds = computed(() => new Set(goals.value
  .filter((goal) => goal.id !== editingId.value)
  .map((goal) => goal.account_id)))

const availableAccounts = computed(() => accounts.value.filter((account) =>
  !account.is_archived && !usedAccountIds.value.has(account.id),
))

const selectedAccount = computed(() =>
  accounts.value.find((account) => account.id === form.account_id),
)

onMounted(loadGoals)

async function loadGoals() {
  loading.value = true
  error.value = ''
  if (!supabase || !auth.user) {
    error.value = 'Sign in with Supabase configured to manage savings goals.'
    loading.value = false
    return
  }
  try {
    const [goalResult, accountResult] = await Promise.all([
      supabase.from('savings_goal_progress')
        .select('id, account_id, account_name, title, category, description, target_amount, current_amount, percentage_complete, currency, target_date, status')
        .order('target_date', { ascending: true }),
      supabase.from('financial_account_balances')
        .select('account_id, name, account_type, currency, current_balance, is_archived')
        .eq('is_archived', false).order('name'),
    ])
    if (goalResult.error) throw goalResult.error
    if (accountResult.error) throw accountResult.error
    goals.value = goalResult.data ?? []
    accounts.value = (accountResult.data ?? []).map((account) => ({
      id: account.account_id,
      name: account.name,
      account_type: account.account_type,
      currency: account.currency,
      current_balance: account.current_balance,
      is_archived: account.is_archived,
    }))
  } catch (caught) {
    error.value = getErrorMessage(caught, 'Could not load savings goals.')
  } finally {
    loading.value = false
  }
}

function resetForm() {
  editingId.value = null
  form.account_id = ''
  form.title = ''
  form.category = 'Emergency fund'
  form.description = ''
  form.target_amount = ''
  form.target_date = ''
  form.status = 'active'
}

function openCreate() {
  resetForm()
  formOpen.value = true
  message.value = ''
}

function editGoal(goal: SavingsGoal) {
  editingId.value = goal.id
  form.account_id = goal.account_id
  form.title = goal.title
  form.category = goal.category
  form.description = goal.description ?? ''
  form.target_amount = String(goal.target_amount)
  form.target_date = goal.target_date ?? ''
  form.status = goal.status
  formOpen.value = true
  message.value = ''
}

async function saveGoal() {
  error.value = ''
  message.value = ''
  if (!supabase || !auth.user) {
    error.value = 'Sign in to save a savings goal.'
    return
  }
  const targetAmount = Number(form.target_amount)
  if (!form.account_id) {
    error.value = 'Choose a dedicated savings account.'
    return
  }
  if (!Number.isFinite(targetAmount) || targetAmount <= 0) {
    error.value = 'Target amount must be greater than zero.'
    return
  }
  saving.value = true
  try {
    const values = {
      user_id: auth.user.id,
      account_id: form.account_id,
      title: form.title.trim(),
      category: form.category.trim(),
      description: form.description.trim() || null,
      target_amount: targetAmount,
      currency: selectedAccount.value?.currency,
      target_date: form.target_date || null,
      status: form.status,
    }
    const result = editingId.value
      ? await supabase.from('savings_goals').update({
          user_id: values.user_id,
          title: values.title,
          category: values.category,
          description: values.description,
          target_amount: values.target_amount,
          target_date: values.target_date,
          status: values.status,
        }).eq('id', editingId.value).eq('user_id', auth.user.id)
      : await supabase.from('savings_goals').insert(values)
    if (result.error) throw result.error
    const wasEditing = Boolean(editingId.value)
    formOpen.value = false
    resetForm()
    message.value = wasEditing ? 'Savings goal updated.' : 'Savings goal created.'
    await loadGoals()
  } catch (caught) {
    error.value = getErrorMessage(caught, 'Could not save savings goal.')
  } finally {
    saving.value = false
  }
}

async function deleteGoal(goal: SavingsGoal) {
  if (!supabase || !auth.user || !window.confirm(`Delete "${goal.title}"? This will not delete the linked account or its transactions.`)) return
  error.value = ''
  message.value = ''
  try {
    const { error: deleteError } = await supabase.from('savings_goals').delete()
      .eq('id', goal.id).eq('user_id', auth.user.id)
    if (deleteError) throw deleteError
    message.value = 'Savings goal deleted.'
    await loadGoals()
  } catch (caught) {
    error.value = getErrorMessage(caught, 'Could not delete savings goal.')
  }
}
</script>

<template>
  <div class="space-y-5">
    <div class="flex flex-wrap items-end justify-between gap-3">
      <div>
        <p class="text-sm text-slate-500">Personal finance</p>
        <h2 class="mt-1 text-2xl font-semibold">Savings goals</h2>
        <p class="mt-1 text-sm text-slate-500">Progress comes from the live balance of one dedicated linked account per goal.</p>
      </div>
      <button class="inline-flex h-10 items-center gap-2 rounded-md bg-slate-900 px-4 text-sm text-white dark:bg-slate-100 dark:text-slate-950" @click="openCreate"><Plus :size="16" /> Add savings goal</button>
    </div>
    <p v-if="error" role="alert" class="rounded-md bg-red-50 px-3 py-2 text-sm text-red-700 dark:bg-red-950 dark:text-red-300">{{ error }}</p>
    <p v-if="message" role="status" class="text-sm text-emerald-700 dark:text-emerald-400">{{ message }}</p>

    <section v-if="formOpen" class="rounded-lg border border-slate-200 bg-white p-5 dark:border-slate-800 dark:bg-slate-900">
      <div class="flex items-center justify-between"><h3 class="font-semibold">{{ editingId ? 'Edit savings goal' : 'New savings goal' }}</h3><button aria-label="Close savings goal form" @click="formOpen = false"><X :size="18" /></button></div>
      <form class="mt-4 grid gap-4 sm:grid-cols-2 lg:grid-cols-3" @submit.prevent="saveGoal">
        <label class="text-sm font-medium">Goal title<input v-model="form.title" required maxlength="120" placeholder="Emergency fund" class="mt-1 h-10 w-full rounded-md border border-slate-300 px-3 dark:border-slate-700 dark:bg-slate-950" /></label>
        <label class="text-sm font-medium">Category<input v-model="form.category" required maxlength="80" list="savings-category-list" class="mt-1 h-10 w-full rounded-md border border-slate-300 px-3 dark:border-slate-700 dark:bg-slate-950" /><datalist id="savings-category-list"><option>Emergency fund</option><option>Education</option><option>Business</option><option>Housing</option><option>Travel</option><option>Personal purchase</option></datalist></label>
        <label class="text-sm font-medium">Target amount ({{ selectedAccount?.currency ?? 'select account' }})<input v-model="form.target_amount" type="number" min="0.01" step="0.01" required class="mt-1 h-10 w-full rounded-md border border-slate-300 px-3 dark:border-slate-700 dark:bg-slate-950" /></label>
        <label class="text-sm font-medium">Dedicated account
          <select v-model="form.account_id" required :disabled="Boolean(editingId)" class="mt-1 h-10 w-full rounded-md border border-slate-300 bg-white px-3 disabled:opacity-60 dark:border-slate-700 dark:bg-slate-950">
            <option value="" disabled>Select account</option><option v-for="account in availableAccounts" :key="account.id" :value="account.id">{{ account.name }} · {{ account.currency }}</option>
          </select>
          <small v-if="editingId" class="mt-1 block font-normal text-slate-500">The account is fixed so your progress history stays consistent.</small>
        </label>
        <label class="text-sm font-medium">Target date<input v-model="form.target_date" type="date" class="mt-1 h-10 w-full rounded-md border border-slate-300 px-3 dark:border-slate-700 dark:bg-slate-950" /></label>
        <label class="text-sm font-medium">Status<select v-model="form.status" class="mt-1 h-10 w-full rounded-md border border-slate-300 bg-white px-3 dark:border-slate-700 dark:bg-slate-950"><option value="active">Active</option><option value="paused">Paused</option><option value="completed">Completed</option></select></label>
        <label class="text-sm font-medium sm:col-span-2 lg:col-span-3">Description<textarea v-model="form.description" maxlength="2000" rows="2" class="mt-1 w-full rounded-md border border-slate-300 px-3 py-2 dark:border-slate-700 dark:bg-slate-950"></textarea></label>
        <div class="flex gap-2 sm:col-span-2 lg:col-span-3"><button :disabled="saving" class="h-10 rounded-md bg-slate-900 px-4 text-sm text-white disabled:opacity-50 dark:bg-slate-100 dark:text-slate-950">{{ saving ? 'Saving…' : editingId ? 'Save changes' : 'Create goal' }}</button><button type="button" class="h-10 rounded-md border border-slate-300 px-4 text-sm dark:border-slate-700" @click="formOpen = false">Cancel</button></div>
      </form>
    </section>

    <p v-if="loading" role="status" class="text-sm text-slate-500">Loading savings goals…</p>
    <div v-else-if="!goals.length" class="rounded-lg border border-dashed border-slate-300 bg-white p-8 text-center dark:border-slate-700 dark:bg-slate-900"><p class="font-medium">No savings goals yet</p><p class="mt-1 text-sm text-slate-500">Create a goal and link a dedicated account. Transfers to and from that account automatically change its progress.</p></div>
    <div v-else class="grid gap-4 lg:grid-cols-2">
      <article v-for="goal in goals" :key="goal.id" class="rounded-lg border border-slate-200 bg-white p-5 dark:border-slate-800 dark:bg-slate-900">
        <div class="flex items-start justify-between gap-3"><div><h3 class="font-semibold">{{ goal.title }}</h3><p class="mt-1 text-sm text-slate-500">{{ goal.category }} · {{ goal.account_name }} · {{ goal.status }}</p></div><p v-if="goal.target_date" class="text-sm text-slate-500">{{ goal.target_date }}</p></div>
        <div class="mt-5 flex items-end justify-between gap-2"><p class="text-xl font-semibold">{{ formatCurrency(goal.current_amount, goal.currency) }}</p><p class="text-sm text-slate-500">of {{ formatCurrency(goal.target_amount, goal.currency) }}</p></div>
        <div class="mt-3 h-2 overflow-hidden rounded-full bg-slate-100 dark:bg-slate-800"><div class="h-full rounded-full bg-emerald-500" :style="{ width: `${goal.percentage_complete}%` }"></div></div>
        <p class="mt-2 text-sm text-slate-500">{{ Number(goal.percentage_complete).toFixed(0) }}% complete</p>
        <div class="mt-4 flex flex-wrap gap-3 text-sm"><RouterLink :to="{ path: '/transactions', query: { new: '1', type: 'transfer', destination_account_id: goal.account_id } }" class="inline-flex items-center gap-1 font-medium underline">Add contribution <ArrowRight :size="14" /></RouterLink><button class="underline" @click="editGoal(goal)">Edit</button><button class="text-red-600 underline" @click="deleteGoal(goal)">Delete goal</button></div>
      </article>
    </div>
  </div>
</template>
