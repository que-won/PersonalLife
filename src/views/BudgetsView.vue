<script setup lang="ts">
import { onMounted, reactive, ref } from 'vue'
import { Plus, X } from '@lucide/vue'
import { supabase } from '../lib/supabase'
import { expenseCategories, type Currency } from '../lib/finance'
import { formatCurrency } from '../lib/format'
import { getErrorMessage } from '../lib/errors'
import { useAuthStore } from '../stores/auth'

type Budget = {
  id: string
  name: string
  category: string
  period_type: 'daily' | 'weekly' | 'monthly' | 'annual'
  amount: number | string
  currency: Currency
  starts_on: string
  ends_on: string | null
  is_active: boolean
  cycle_start: string
  cycle_end: string
  actual_spending: number | string
  remaining_amount: number | string
  percentage_used: number | string
}

const auth = useAuthStore()
const budgets = ref<Budget[]>([])
const loading = ref(true)
const saving = ref(false)
const formOpen = ref(false)
const editingId = ref<string | null>(null)
const error = ref('')
const message = ref('')
const form = reactive({
  name: '',
  category: '',
  period_type: 'monthly' as Budget['period_type'],
  amount: '',
  currency: 'USD' as Currency,
  starts_on: new Date().toISOString().slice(0, 10),
  ends_on: '',
  is_active: true,
})

onMounted(loadBudgets)

async function loadBudgets() {
  loading.value = true
  error.value = ''
  if (!supabase || !auth.user) {
    error.value = 'Sign in with Supabase configured to manage budgets.'
    loading.value = false
    return
  }
  try {
    const { data, error: queryError } = await supabase.from('budget_spending')
      .select('id, name, category, period_type, amount, currency, starts_on, ends_on, is_active, actual_spending, remaining_amount, percentage_used')
      .order('is_active', { ascending: false }).order('name')
    if (queryError) throw queryError
    budgets.value = (data ?? []) as Budget[]
  } catch (caught) {
    error.value = getErrorMessage(caught, 'Could not load budgets.')
  } finally {
    loading.value = false
  }
}

function resetForm() {
  editingId.value = null
  form.name = ''
  form.category = ''
  form.period_type = 'monthly'
  form.amount = ''
  form.currency = 'USD'
  form.starts_on = new Date().toISOString().slice(0, 10)
  form.ends_on = ''
  form.is_active = true
}

function openCreate() {
  resetForm()
  formOpen.value = true
}

function editBudget(budget: Budget) {
  editingId.value = budget.id
  form.name = budget.name
  form.category = budget.category
  form.period_type = budget.period_type
  form.amount = String(budget.amount)
  form.currency = budget.currency
  form.starts_on = budget.starts_on
  form.ends_on = budget.ends_on ?? ''
  form.is_active = budget.is_active
  formOpen.value = true
}

async function saveBudget() {
  error.value = ''
  message.value = ''
  if (!supabase || !auth.user) {
    error.value = 'Sign in to save a budget.'
    return
  }
  const amount = Number(form.amount)
  if (!Number.isFinite(amount) || amount <= 0) {
    error.value = 'Budget amount must be greater than zero.'
    return
  }
  if (form.ends_on && form.ends_on < form.starts_on) {
    error.value = 'The end date must be on or after the start date.'
    return
  }
  saving.value = true
  try {
    const values = {
      user_id: auth.user.id,
      name: form.name.trim(),
      category: form.category.trim(),
      period_type: form.period_type,
      amount,
      currency: form.currency,
      starts_on: form.starts_on,
      ends_on: form.ends_on || null,
      is_active: form.is_active,
    }
    const result = editingId.value
      ? await supabase.from('budgets').update(values).eq('id', editingId.value).eq('user_id', auth.user.id)
      : await supabase.from('budgets').insert(values)
    if (result.error) throw result.error
    const wasEditing = Boolean(editingId.value)
    formOpen.value = false
    resetForm()
    message.value = wasEditing ? 'Budget updated.' : 'Budget created.'
    await loadBudgets()
  } catch (caught) {
    error.value = getErrorMessage(caught, 'Could not save budget.')
  } finally {
    saving.value = false
  }
}

async function deleteBudget(budget: Budget) {
  if (!supabase || !auth.user || !window.confirm(`Delete the "${budget.name}" budget?`)) return
  error.value = ''
  message.value = ''
  try {
    const { error: deleteError } = await supabase.from('budgets').delete()
      .eq('id', budget.id).eq('user_id', auth.user.id)
    if (deleteError) throw deleteError
    message.value = 'Budget deleted.'
    await loadBudgets()
  } catch (caught) {
    error.value = getErrorMessage(caught, 'Could not delete budget.')
  }
}

function periodLabel(period: string) {
  return ({ daily: 'Daily', weekly: 'Weekly', monthly: 'Monthly', annual: 'Annual' } as Record<string, string>)[period] ?? period
}
</script>

<template>
  <div class="space-y-5">
    <div class="flex flex-wrap items-end justify-between gap-3">
      <div>
        <p class="text-sm text-slate-500">Personal finance</p>
        <h2 class="mt-1 text-2xl font-semibold">Budgets</h2>
        <p class="mt-1 text-sm text-slate-500">Actual spending is calculated from expense transactions in the same category and currency.</p>
      </div>
      <button class="inline-flex h-10 items-center gap-2 rounded-md bg-slate-900 px-4 text-sm text-white dark:bg-slate-100 dark:text-slate-950" @click="openCreate"><Plus :size="16" /> Add budget</button>
    </div>

    <p v-if="error" role="alert" class="rounded-md bg-red-50 px-3 py-2 text-sm text-red-700 dark:bg-red-950 dark:text-red-300">{{ error }}</p>
    <p v-if="message" role="status" class="text-sm text-emerald-700 dark:text-emerald-400">{{ message }}</p>

    <section v-if="formOpen" class="rounded-lg border border-slate-200 bg-white p-5 dark:border-slate-800 dark:bg-slate-900">
      <div class="flex items-center justify-between"><h3 class="font-semibold">{{ editingId ? 'Edit budget' : 'New budget' }}</h3><button aria-label="Close budget form" @click="formOpen = false"><X :size="18" /></button></div>
      <form class="mt-4 grid gap-4 sm:grid-cols-2 lg:grid-cols-3" @submit.prevent="saveBudget">
        <label class="text-sm font-medium">Budget name<input v-model="form.name" required maxlength="100" class="mt-1 h-10 w-full rounded-md border border-slate-300 px-3 dark:border-slate-700 dark:bg-slate-950" /></label>
        <label class="text-sm font-medium">Expense category<input v-model="form.category" required maxlength="100" list="expense-category-list" class="mt-1 h-10 w-full rounded-md border border-slate-300 px-3 dark:border-slate-700 dark:bg-slate-950" /><datalist id="expense-category-list"><option v-for="category in expenseCategories" :key="category" :value="category" /></datalist></label>
        <label class="text-sm font-medium">Period<select v-model="form.period_type" class="mt-1 h-10 w-full rounded-md border border-slate-300 bg-white px-3 dark:border-slate-700 dark:bg-slate-950"><option value="daily">Daily</option><option value="weekly">Weekly</option><option value="monthly">Monthly</option><option value="annual">Annual</option></select></label>
        <label class="text-sm font-medium">Limit<input v-model="form.amount" type="number" min="0.01" step="0.01" required class="mt-1 h-10 w-full rounded-md border border-slate-300 px-3 dark:border-slate-700 dark:bg-slate-950" /></label>
        <label class="text-sm font-medium">Currency<select v-model="form.currency" class="mt-1 h-10 w-full rounded-md border border-slate-300 bg-white px-3 dark:border-slate-700 dark:bg-slate-950"><option value="USD">USD</option><option value="LRD">LRD</option></select></label>
        <label class="text-sm font-medium">Starts on<input v-model="form.starts_on" type="date" required class="mt-1 h-10 w-full rounded-md border border-slate-300 px-3 dark:border-slate-700 dark:bg-slate-950" /></label>
        <label class="text-sm font-medium">Ends on (optional)<input v-model="form.ends_on" type="date" :min="form.starts_on" class="mt-1 h-10 w-full rounded-md border border-slate-300 px-3 dark:border-slate-700 dark:bg-slate-950" /></label>
        <label class="flex items-center gap-2 self-end pb-2 text-sm"><input v-model="form.is_active" type="checkbox" />Budget active</label>
        <div class="flex gap-2 sm:col-span-2 lg:col-span-3"><button :disabled="saving" class="h-10 rounded-md bg-slate-900 px-4 text-sm text-white disabled:opacity-50 dark:bg-slate-100 dark:text-slate-950">{{ saving ? 'Saving…' : editingId ? 'Save changes' : 'Create budget' }}</button><button type="button" class="h-10 rounded-md border border-slate-300 px-4 text-sm dark:border-slate-700" @click="formOpen = false">Cancel</button></div>
      </form>
    </section>

    <p v-if="loading" role="status" class="text-sm text-slate-500">Loading budgets…</p>
    <div v-else-if="!budgets.length" class="rounded-lg border border-dashed border-slate-300 bg-white p-8 text-center dark:border-slate-700 dark:bg-slate-900"><p class="font-medium">No budgets yet</p><p class="mt-1 text-sm text-slate-500">Create a category budget to compare its limit with actual expenses.</p></div>
    <div v-else class="grid gap-4 lg:grid-cols-2">
      <article v-for="budget in budgets" :key="budget.id" class="rounded-lg border border-slate-200 bg-white p-5 dark:border-slate-800 dark:bg-slate-900">
        <div class="flex items-start justify-between gap-3">
          <div><h3 class="font-semibold">{{ budget.name }}</h3><p class="mt-1 text-sm text-slate-500">{{ budget.category }} · {{ periodLabel(budget.period_type) }} · {{ budget.currency }}</p></div>
          <span v-if="!budget.is_active" class="rounded bg-slate-100 px-2 py-1 text-xs text-slate-500 dark:bg-slate-800">Paused</span>
        </div>
        <div class="mt-5 flex items-end justify-between gap-2"><p class="text-xl font-semibold">{{ formatCurrency(budget.actual_spending, budget.currency) }} <span class="text-sm font-normal text-slate-500">spent</span></p><p class="text-sm text-slate-500">of {{ formatCurrency(budget.amount, budget.currency) }}</p></div>
        <div class="mt-3 h-2 overflow-hidden rounded-full bg-slate-100 dark:bg-slate-800"><div class="h-full rounded-full" :class="Number(budget.actual_spending) > Number(budget.amount) ? 'bg-red-500' : 'bg-emerald-500'" :style="{ width: `${budget.percentage_used}%` }"></div></div>
        <p class="mt-2 text-sm" :class="Number(budget.remaining_amount) < 0 ? 'text-red-600' : 'text-slate-500'">{{ formatCurrency(budget.remaining_amount, budget.currency) }} remaining · cycle {{ budget.cycle_start }}–{{ budget.cycle_end }}</p>
        <div class="mt-4 flex gap-3 text-sm"><button class="underline" @click="editBudget(budget)">Edit</button><button class="text-red-600 underline" @click="deleteBudget(budget)">Delete</button></div>
      </article>
    </div>
  </div>
</template>
