<script setup lang="ts">
import { computed, onMounted, reactive, ref } from 'vue'
import { Check, Plus, Target, X } from '@lucide/vue'
import { supabase } from '../lib/supabase'
import { currentLocalDate } from '../lib/finance'
import { getErrorMessage } from '../lib/errors'
import { useAuthStore } from '../stores/auth'

type GoalStatus = 'active' | 'paused' | 'completed' | 'archived'
type GoalPriority = 'low' | 'medium' | 'high'
type GoalFilter = 'all' | GoalStatus
type Goal = {
  id: string
  title: string
  category: string
  description: string | null
  target_date: string | null
  priority: GoalPriority
  status: GoalStatus
  progress_percent: number
  created_at: string
}

const auth = useAuthStore()
const goals = ref<Goal[]>([])
const loading = ref(true)
const saving = ref(false)
const deletingId = ref<string | null>(null)
const formOpen = ref(false)
const editing = ref<Goal | null>(null)
const error = ref('')
const message = ref('')
const filter = ref<GoalFilter>('all')
const filterOptions: Array<{ value: GoalFilter; label: string }> = [
  { value: 'all', label: 'All goals' },
  { value: 'active', label: 'Active' },
  { value: 'paused', label: 'Paused' },
  { value: 'completed', label: 'Completed' },
  { value: 'archived', label: 'Archived' },
]

const form = reactive({
  title: '',
  category: 'Personal',
  description: '',
  target_date: '',
  priority: 'medium' as GoalPriority,
  status: 'active' as GoalStatus,
  progress_percent: '0',
})

const visibleGoals = computed(() => filter.value === 'all'
  ? goals.value
  : goals.value.filter((goal) => goal.status === filter.value),
)
const activeCount = computed(() => goals.value.filter((goal) => goal.status === 'active').length)
const completedCount = computed(() => goals.value.filter((goal) => goal.status === 'completed').length)
const overdueCount = computed(() => goals.value.filter((goal) =>
  goal.status === 'active' && goal.target_date && goal.target_date < currentLocalDate(),
).length)
const averageProgress = computed(() => goals.value.length
  ? Math.round(goals.value.reduce((sum, goal) => sum + goal.progress_percent, 0) / goals.value.length)
  : 0,
)

onMounted(loadGoals)

async function loadGoals() {
  loading.value = true
  error.value = ''
  if (!supabase || !auth.user) {
    error.value = 'Sign in with Supabase configured to manage your goals.'
    loading.value = false
    return
  }
  try {
    const { data, error: queryError } = await supabase.from('personal_goals')
      .select('id, title, category, description, target_date, priority, status, progress_percent, created_at')
      .order('status').order('target_date', { nullsFirst: false }).order('created_at', { ascending: false })
    if (queryError) throw queryError
    goals.value = data ?? []
  } catch (caught) {
    error.value = getErrorMessage(caught, 'Could not load goals.')
  } finally {
    loading.value = false
  }
}

function resetForm() {
  editing.value = null
  form.title = ''
  form.category = 'Personal'
  form.description = ''
  form.target_date = ''
  form.priority = 'medium'
  form.status = 'active'
  form.progress_percent = '0'
}

function openCreate() {
  resetForm()
  formOpen.value = true
  message.value = ''
}

function openEdit(goal: Goal) {
  editing.value = goal
  form.title = goal.title
  form.category = goal.category
  form.description = goal.description ?? ''
  form.target_date = goal.target_date ?? ''
  form.priority = goal.priority
  form.status = goal.status
  form.progress_percent = String(goal.progress_percent)
  formOpen.value = true
  message.value = ''
}

async function saveGoal() {
  if (!supabase || !auth.user) {
    error.value = 'Sign in to save this goal.'
    return
  }
  error.value = ''
  message.value = ''
  const progress = form.status === 'completed' ? 100 : Number(form.progress_percent)
  if (!Number.isInteger(progress) || progress < 0 || progress > 100) {
    error.value = 'Progress must be a whole number from 0 to 100.'
    return
  }
  saving.value = true
  try {
    const values = {
      user_id: auth.user.id,
      title: form.title.trim(),
      category: form.category.trim(),
      description: form.description.trim() || null,
      target_date: form.target_date || null,
      priority: form.priority,
      status: form.status,
      progress_percent: progress,
    }
    const result = editing.value
      ? await supabase.from('personal_goals').update(values)
        .eq('id', editing.value.id).eq('user_id', auth.user.id)
      : await supabase.from('personal_goals').insert(values)
    if (result.error) throw result.error
    const wasEditing = Boolean(editing.value)
    formOpen.value = false
    resetForm()
    message.value = wasEditing ? 'Goal updated.' : 'Goal created.'
    await loadGoals()
  } catch (caught) {
    error.value = getErrorMessage(caught, 'Could not save this goal.')
  } finally {
    saving.value = false
  }
}

async function completeGoal(goal: Goal) {
  if (!supabase || !auth.user || goal.status === 'completed') return
  error.value = ''
  message.value = ''
  try {
    const { error: updateError } = await supabase.from('personal_goals')
      .update({ status: 'completed', progress_percent: 100 })
      .eq('id', goal.id).eq('user_id', auth.user.id)
    if (updateError) throw updateError
    message.value = `"${goal.title}" marked complete.`
    await loadGoals()
  } catch (caught) {
    error.value = getErrorMessage(caught, 'Could not complete this goal.')
  }
}

async function deleteGoal(goal: Goal) {
  if (!supabase || !auth.user ||
      !window.confirm(`Delete "${goal.title}"? This permanently removes the goal.`)) return
  error.value = ''
  message.value = ''
  deletingId.value = goal.id
  try {
    const { error: deleteError } = await supabase.from('personal_goals')
      .delete().eq('id', goal.id).eq('user_id', auth.user.id)
    if (deleteError) throw deleteError
    message.value = 'Goal deleted.'
    await loadGoals()
  } catch (caught) {
    error.value = getErrorMessage(caught, 'Could not delete this goal.')
  } finally {
    deletingId.value = null
  }
}

function statusLabel(status: GoalStatus) {
  return status.charAt(0).toUpperCase() + status.slice(1)
}

function isOverdue(goal: Goal) {
  return goal.status === 'active' && Boolean(goal.target_date && goal.target_date < currentLocalDate())
}
</script>

<template>
  <div class="space-y-5">
    <div class="flex flex-wrap items-end justify-between gap-3">
      <div>
        <p class="text-sm text-slate-500">Growth & productivity</p>
        <h2 class="mt-1 text-2xl font-semibold">Goals</h2>
        <p class="mt-1 text-sm text-slate-500">Set meaningful targets, track progress, and celebrate what you complete.</p>
      </div>
      <button class="inline-flex h-10 items-center gap-2 rounded-md bg-slate-900 px-4 text-sm font-medium text-white dark:bg-slate-100 dark:text-slate-950" @click="openCreate">
        <Plus :size="16" /> Add goal
      </button>
    </div>

    <p v-if="error" role="alert" class="rounded-md bg-red-50 px-3 py-2 text-sm text-red-700 dark:bg-red-950 dark:text-red-300">{{ error }}</p>
    <p v-if="message" role="status" class="text-sm text-emerald-700 dark:text-emerald-400">{{ message }}</p>

    <section class="grid gap-3 sm:grid-cols-2 xl:grid-cols-4">
      <article class="rounded-lg border border-slate-200 bg-white p-4 dark:border-slate-800 dark:bg-slate-900">
        <p class="text-sm text-slate-500">Active goals</p><p class="mt-2 text-2xl font-semibold">{{ activeCount }}</p>
      </article>
      <article class="rounded-lg border border-slate-200 bg-white p-4 dark:border-slate-800 dark:bg-slate-900">
        <p class="text-sm text-slate-500">Completed</p><p class="mt-2 text-2xl font-semibold">{{ completedCount }}</p>
      </article>
      <article class="rounded-lg border border-slate-200 bg-white p-4 dark:border-slate-800 dark:bg-slate-900">
        <p class="text-sm text-slate-500">Past target date</p><p class="mt-2 text-2xl font-semibold">{{ overdueCount }}</p>
      </article>
      <article class="rounded-lg border border-slate-200 bg-white p-4 dark:border-slate-800 dark:bg-slate-900">
        <p class="text-sm text-slate-500">Average progress</p><p class="mt-2 text-2xl font-semibold">{{ averageProgress }}%</p>
      </article>
    </section>

    <section v-if="formOpen" role="dialog" aria-modal="true" aria-labelledby="goal-form-heading" class="rounded-lg border border-slate-200 bg-white p-5 dark:border-slate-800 dark:bg-slate-900">
      <div class="flex items-center justify-between">
        <h3 id="goal-form-heading" class="font-semibold">{{ editing ? 'Edit goal' : 'Create a goal' }}</h3>
        <button aria-label="Close goal form" class="rounded p-1 hover:bg-slate-100 dark:hover:bg-slate-800" @click="formOpen = false"><X :size="18" /></button>
      </div>
      <form class="mt-4 grid gap-4 sm:grid-cols-2 lg:grid-cols-3" @submit.prevent="saveGoal">
        <label class="text-sm font-medium">Goal title
          <input v-model="form.title" required maxlength="160" placeholder="Build a consistent morning routine" class="mt-1 h-10 w-full rounded-md border border-slate-300 px-3 dark:border-slate-700 dark:bg-slate-950" />
        </label>
        <label class="text-sm font-medium">Area
          <select v-model="form.category" class="mt-1 h-10 w-full rounded-md border border-slate-300 bg-white px-3 dark:border-slate-700 dark:bg-slate-950">
            <option>Personal</option><option>Health</option><option>Career</option><option>Education</option><option>Finance</option><option>Relationships</option><option>Spirituality</option><option>Other</option>
          </select>
        </label>
        <label class="text-sm font-medium">Priority
          <select v-model="form.priority" class="mt-1 h-10 w-full rounded-md border border-slate-300 bg-white px-3 dark:border-slate-700 dark:bg-slate-950">
            <option value="low">Low</option><option value="medium">Medium</option><option value="high">High</option>
          </select>
        </label>
        <label class="text-sm font-medium">Target date
          <input v-model="form.target_date" type="date" class="mt-1 h-10 w-full rounded-md border border-slate-300 px-3 dark:border-slate-700 dark:bg-slate-950" />
        </label>
        <label class="text-sm font-medium">Status
          <select v-model="form.status" class="mt-1 h-10 w-full rounded-md border border-slate-300 bg-white px-3 dark:border-slate-700 dark:bg-slate-950">
            <option value="active">Active</option><option value="paused">Paused</option><option value="completed">Completed</option><option value="archived">Archived</option>
          </select>
        </label>
        <label class="text-sm font-medium">Progress: {{ form.status === 'completed' ? 100 : form.progress_percent }}%
          <input v-model="form.progress_percent" type="range" min="0" max="100" step="1" :disabled="form.status === 'completed'" class="mt-3 block w-full accent-slate-900 disabled:opacity-50 dark:accent-slate-100" />
        </label>
        <label class="text-sm font-medium sm:col-span-2 lg:col-span-3">Description
          <textarea v-model="form.description" maxlength="4000" rows="3" placeholder="Why this matters and what success looks like" class="mt-1 w-full rounded-md border border-slate-300 px-3 py-2 dark:border-slate-700 dark:bg-slate-950"></textarea>
        </label>
        <div class="flex gap-2 sm:col-span-2 lg:col-span-3">
          <button :disabled="saving" class="h-10 rounded-md bg-slate-900 px-4 text-sm text-white disabled:opacity-50 dark:bg-slate-100 dark:text-slate-950">{{ saving ? 'Saving…' : editing ? 'Save changes' : 'Create goal' }}</button>
          <button type="button" class="h-10 rounded-md border border-slate-300 px-4 text-sm dark:border-slate-700" @click="formOpen = false">Cancel</button>
        </div>
      </form>
    </section>

    <section class="flex flex-wrap gap-2" aria-label="Filter goals">
      <button v-for="option in filterOptions" :key="option.value" class="rounded-md border px-3 py-1.5 text-sm" :class="filter === option.value ? 'border-slate-900 bg-slate-900 text-white dark:border-slate-100 dark:bg-slate-100 dark:text-slate-950' : 'border-slate-300 dark:border-slate-700'" @click="filter = option.value">{{ option.label }}</button>
    </section>

    <p v-if="loading" role="status" class="text-sm text-slate-500">Loading goals…</p>
    <div v-else-if="!visibleGoals.length" class="rounded-lg border border-dashed border-slate-300 bg-white p-8 text-center dark:border-slate-700 dark:bg-slate-900">
      <Target :size="28" class="mx-auto text-slate-400" />
      <p class="mt-3 font-medium">{{ goals.length ? 'No goals in this view' : 'Start with one meaningful goal' }}</p>
      <p class="mt-1 text-sm text-slate-500">Add a goal to define your target, timeline, and progress.</p>
      <button v-if="!goals.length" class="mt-4 text-sm font-medium underline" @click="openCreate">Create your first goal</button>
    </div>
    <section v-else class="grid gap-4 lg:grid-cols-2">
      <article v-for="goal in visibleGoals" :key="goal.id" class="rounded-lg border border-slate-200 bg-white p-5 dark:border-slate-800 dark:bg-slate-900">
        <div class="flex items-start justify-between gap-3">
          <div class="min-w-0">
            <div class="flex flex-wrap items-center gap-2">
              <h3 class="font-semibold">{{ goal.title }}</h3>
              <span class="rounded-full bg-slate-100 px-2 py-0.5 text-xs text-slate-600 dark:bg-slate-800 dark:text-slate-300">{{ statusLabel(goal.status) }}</span>
            </div>
            <p class="mt-1 text-sm text-slate-500">{{ goal.category }} · {{ goal.priority }} priority<span v-if="goal.target_date"> · Due {{ goal.target_date }}</span></p>
          </div>
          <span v-if="isOverdue(goal)" class="shrink-0 rounded bg-amber-50 px-2 py-1 text-xs text-amber-800 dark:bg-amber-950 dark:text-amber-300">Past due</span>
        </div>
        <p v-if="goal.description" class="mt-3 whitespace-pre-wrap text-sm text-slate-600 dark:text-slate-300">{{ goal.description }}</p>
        <div class="mt-5">
          <div class="mb-1.5 flex justify-between text-xs text-slate-500"><span>Progress</span><span>{{ goal.progress_percent }}%</span></div>
          <div class="h-2 overflow-hidden rounded-full bg-slate-100 dark:bg-slate-800" role="progressbar" :aria-valuenow="goal.progress_percent" aria-valuemin="0" aria-valuemax="100" :aria-label="`${goal.title} progress`">
            <div class="h-full rounded-full bg-slate-900 transition-[width] dark:bg-slate-100" :style="{ width: `${goal.progress_percent}%` }"></div>
          </div>
        </div>
        <div class="mt-4 flex flex-wrap items-center gap-3 text-sm">
          <button class="underline" @click="openEdit(goal)">Edit</button>
          <button v-if="goal.status !== 'completed'" class="inline-flex items-center gap-1 font-medium text-emerald-700 underline dark:text-emerald-400" @click="completeGoal(goal)"><Check :size="15" /> Complete</button>
          <button :disabled="deletingId === goal.id" class="text-red-600 underline disabled:opacity-50" @click="deleteGoal(goal)">{{ deletingId === goal.id ? 'Deleting…' : 'Delete' }}</button>
        </div>
      </article>
    </section>
  </div>
</template>
