<script setup lang="ts">
import { computed, onMounted, reactive, ref, watch } from 'vue'
import { Check, Plus, X } from '@lucide/vue'
import { useRoute } from 'vue-router'
import { supabase } from '../lib/supabase'
import { currentLocalDate } from '../lib/finance'
import { getErrorMessage } from '../lib/errors'
import { useAuthStore } from '../stores/auth'

type LifeModule =
  | 'achievement' | 'education' | 'skill' | 'career' | 'project' | 'task'
  | 'journal' | 'relationship' | 'health'
type EntryStatus = 'planned' | 'active' | 'in_progress' | 'completed' | 'paused' | 'archived'
type EntryPriority = 'low' | 'medium' | 'high'
type EntryFilter = LifeModule | 'all'
type LifeEntry = {
  id: string
  user_id: string
  module: LifeModule
  parent_id: string | null
  title: string
  category: string
  details: string | null
  occurred_on: string | null
  start_date: string | null
  target_date: string | null
  priority: EntryPriority | null
  status: EntryStatus
  progress_percent: number | null
  mood: number | null
  tags: string[]
  created_at: string
}
type ModuleConfig = {
  title: string
  subtitle: string
  modules: LifeModule[]
  addLabels: Partial<Record<LifeModule, string>>
  filterLabels?: Partial<Record<LifeModule, string>>
}

const configs: Record<string, ModuleConfig> = {
  '/achievements': {
    title: 'Achievements',
    subtitle: 'Keep a record of milestones, wins, and moments you are proud of.',
    modules: ['achievement'],
    addLabels: { achievement: 'Add achievement' },
  },
  '/education': {
    title: 'Education & Skills',
    subtitle: 'Organize learning, courses, certifications, and the skills you are building.',
    modules: ['education', 'skill'],
    addLabels: { education: 'Add learning item', skill: 'Add skill' },
    filterLabels: { education: 'Learning', skill: 'Skills' },
  },
  '/career': {
    title: 'Career',
    subtitle: 'Track roles, career milestones, and professional development.',
    modules: ['career'],
    addLabels: { career: 'Add career item' },
  },
  '/projects': {
    title: 'Projects & Tasks',
    subtitle: 'Keep projects, next actions, due dates, and progress together.',
    modules: ['project', 'task'],
    addLabels: { project: 'Add project', task: 'Add task' },
    filterLabels: { project: 'Projects', task: 'Tasks' },
  },
  '/journal': {
    title: 'Journal',
    subtitle: 'Write private reflections and revisit them by date, mood, or tags.',
    modules: ['journal'],
    addLabels: { journal: 'Write journal entry' },
  },
  '/relationships': {
    title: 'Relationships',
    subtitle: 'Remember the people who matter and keep personal notes about staying connected.',
    modules: ['relationship'],
    addLabels: { relationship: 'Add person' },
  },
  '/health': {
    title: 'Health & Wellness',
    subtitle: 'Keep a private log of wellness notes, routines, and check-ins.',
    modules: ['health'],
    addLabels: { health: 'Add wellness entry' },
  },
}

const route = useRoute()
const auth = useAuthStore()
const entries = ref<LifeEntry[]>([])
const filter = ref<EntryFilter>('all')
const loading = ref(true)
const saving = ref(false)
const deletingId = ref<string | null>(null)
const formOpen = ref(false)
const editing = ref<LifeEntry | null>(null)
const error = ref('')
const message = ref('')
const form = reactive({
  module: 'achievement' as LifeModule,
  title: '',
  category: '',
  details: '',
  occurred_on: currentLocalDate(),
  start_date: '',
  target_date: '',
  priority: 'medium' as EntryPriority,
  status: 'active' as EntryStatus,
  progress_percent: '0',
  mood: '',
  tags: '',
  parent_id: '',
})

const config = computed(() => configs[route.path] ?? configs['/achievements'])
const activeEntries = computed(() => entries.value.filter((entry) => entry.status !== 'archived'))
const completedEntries = computed(() => entries.value.filter((entry) => entry.status === 'completed'))
const overdueEntries = computed(() => entries.value.filter((entry) =>
  entry.target_date && entry.target_date < currentLocalDate() &&
  !['completed', 'archived'].includes(entry.status),
))
const visibleEntries = computed(() => filter.value === 'all'
  ? entries.value
  : entries.value.filter((entry) => entry.module === filter.value),
)
const filterOptions = computed(() => config.value.modules.length > 1
  ? [
      { value: 'all' as EntryFilter, label: 'All' },
      ...config.value.modules.map((module) => ({
        value: module as EntryFilter,
        label: config.value.filterLabels?.[module] ?? module,
      })),
    ]
  : [],
)
const showProgress = computed(() => hasProgress(form.module))
const showPriority = computed(() => ['career', 'project', 'task'].includes(form.module))
const showStatus = computed(() => ['education', 'skill', 'career', 'project', 'task', 'relationship'].includes(form.module))
const showMood = computed(() => ['journal', 'health'].includes(form.module))
const projectEntries = computed(() => entries.value.filter((entry) =>
  entry.module === 'project' && entry.status !== 'archived',
))
const formTitle = computed(() => editing.value
  ? `Edit ${singularLabel(form.module).toLocaleLowerCase()}`
  : config.value.addLabels[form.module] ?? `Add ${singularLabel(form.module).toLocaleLowerCase()}`,
)

onMounted(async () => {
  setDefaultFilter()
  await loadEntries()
})

watch(() => route.path, async () => {
  formOpen.value = false
  editing.value = null
  setDefaultFilter()
  await loadEntries()
})

function setDefaultFilter() {
  filter.value = config.value.modules.length === 1 ? config.value.modules[0] : 'all'
}

function hasProgress(module: LifeModule) {
  return ['education', 'skill', 'career', 'project', 'task'].includes(module)
}

function singularLabel(module: LifeModule) {
  const labels: Record<LifeModule, string> = {
    achievement: 'Achievement',
    education: 'Learning item',
    skill: 'Skill',
    career: 'Career item',
    project: 'Project',
    task: 'Task',
    journal: 'Journal entry',
    relationship: 'Person',
    health: 'Wellness entry',
  }
  return labels[module]
}

function categoryPlaceholder(module: LifeModule) {
  const labels: Record<LifeModule, string> = {
    achievement: 'Milestone, personal win, award',
    education: 'Course, certification, or degree',
    skill: 'Skill area',
    career: 'Role, company, or professional area',
    project: 'Personal, school, or work project',
    task: 'Next action or task type',
    journal: 'Reflection, gratitude, or idea',
    relationship: 'Family, friend, mentor, or other',
    health: 'Wellness, fitness, sleep, or check-up',
  }
  return labels[module]
}

async function loadEntries() {
  loading.value = true
  error.value = ''
  if (!supabase || !auth.user) {
    error.value = 'Sign in with Supabase configured to use this module.'
    loading.value = false
    return
  }
  try {
    const { data, error: queryError } = await supabase.from('personal_life_entries')
      .select('id, user_id, module, parent_id, title, category, details, occurred_on, start_date, target_date, priority, status, progress_percent, mood, tags, created_at')
      .in('module', config.value.modules)
      .order('created_at', { ascending: false })
      .limit(500)
    if (queryError) throw queryError
    entries.value = data ?? []
  } catch (caught) {
    error.value = getErrorMessage(caught, `Could not load ${config.value.title.toLocaleLowerCase()}.`)
  } finally {
    loading.value = false
  }
}

function defaultCategory(module: LifeModule) {
  const defaults: Record<LifeModule, string> = {
    achievement: 'Personal milestone',
    education: 'Course',
    skill: 'Skill',
    career: 'Career development',
    project: 'Personal project',
    task: 'General',
    journal: 'Reflection',
    relationship: 'Friend',
    health: 'Wellness',
  }
  return defaults[module]
}

function resetForm(module: LifeModule) {
  editing.value = null
  form.module = module
  form.title = ''
  form.category = defaultCategory(module)
  form.details = ''
  form.occurred_on = currentLocalDate()
  form.start_date = ''
  form.target_date = ''
  form.priority = 'medium'
  form.status = module === 'achievement' ? 'completed' : 'active'
  form.progress_percent = module === 'achievement' ? '100' : '0'
  form.mood = ''
  form.tags = ''
  form.parent_id = ''
}

function openCreate(module: LifeModule) {
  resetForm(module)
  formOpen.value = true
  message.value = ''
}

function openEdit(entry: LifeEntry) {
  editing.value = entry
  form.module = entry.module
  form.title = entry.title
  form.category = entry.category
  form.details = entry.details ?? ''
  form.occurred_on = entry.occurred_on ?? currentLocalDate()
  form.start_date = entry.start_date ?? ''
  form.target_date = entry.target_date ?? ''
  form.priority = entry.priority ?? 'medium'
  form.status = entry.status
  form.progress_percent = String(entry.progress_percent ?? 0)
  form.mood = entry.mood === null ? '' : String(entry.mood)
  form.tags = entry.tags.join(', ')
  form.parent_id = entry.parent_id ?? ''
  formOpen.value = true
  message.value = ''
}

function entryValues() {
  const progress = showProgress.value ? Number(form.progress_percent) : null
  const completed = form.module === 'achievement' || form.status === 'completed'
  return {
    user_id: auth.user!.id,
    module: form.module,
    parent_id: form.module === 'task' ? form.parent_id || null : null,
    title: form.title.trim(),
    category: form.category.trim() || defaultCategory(form.module),
    details: form.details.trim() || null,
    occurred_on: ['achievement', 'skill', 'journal', 'relationship', 'health'].includes(form.module)
      ? form.occurred_on || null
      : null,
    start_date: ['education', 'career', 'project'].includes(form.module) ? form.start_date || null : null,
    target_date: ['education', 'career', 'project', 'task'].includes(form.module)
      ? form.target_date || null
      : null,
    priority: showPriority.value ? form.priority : null,
    status: completed ? 'completed' as EntryStatus : form.module === 'achievement' ? 'completed' as EntryStatus : form.status,
    progress_percent: completed && progress !== null ? 100 : progress,
    mood: showMood.value && form.mood ? Number(form.mood) : null,
    tags: form.module === 'journal'
      ? [...new Set(form.tags.split(',').map((tag) => tag.trim()).filter(Boolean))].slice(0, 30)
      : [],
  }
}

async function saveEntry() {
  if (!supabase || !auth.user) {
    error.value = 'Sign in to save this record.'
    return
  }
  error.value = ''
  message.value = ''
  const progress = showProgress.value ? Number(form.progress_percent) : null
  if (progress !== null && (!Number.isInteger(progress) || progress < 0 || progress > 100)) {
    error.value = 'Progress must be a whole number from 0 to 100.'
    return
  }
  const mood = showMood.value && form.mood ? Number(form.mood) : null
  if (mood !== null && (!Number.isInteger(mood) || mood < 1 || mood > 5)) {
    error.value = 'Mood rating must be from 1 to 5.'
    return
  }
  saving.value = true
  try {
    const values = entryValues()
    const result = editing.value
      ? await supabase.from('personal_life_entries').update(values)
        .eq('id', editing.value.id).eq('user_id', auth.user.id)
      : await supabase.from('personal_life_entries').insert(values)
    if (result.error) throw result.error
    const wasEditing = Boolean(editing.value)
    formOpen.value = false
    editing.value = null
    message.value = wasEditing ? 'Record updated.' : `${singularLabel(form.module)} saved.`
    await loadEntries()
  } catch (caught) {
    error.value = getErrorMessage(caught, 'Could not save this record.')
  } finally {
    saving.value = false
  }
}

async function completeEntry(entry: LifeEntry) {
  if (!supabase || !auth.user) return
  error.value = ''
  message.value = ''
  try {
    const { error: updateError } = await supabase.from('personal_life_entries')
      .update({
        status: 'completed',
        progress_percent: entry.progress_percent === null ? null : 100,
      })
      .eq('id', entry.id).eq('user_id', auth.user.id)
    if (updateError) throw updateError
    message.value = `${singularLabel(entry.module)} marked complete.`
    await loadEntries()
  } catch (caught) {
    error.value = getErrorMessage(caught, 'Could not update this record.')
  }
}

async function deleteEntry(entry: LifeEntry) {
  if (!supabase || !auth.user) return
  const warning = entry.module === 'project'
    ? `Delete "${entry.title}" and all tasks inside it?`
    : `Delete "${entry.title}"? This permanently removes the record.`
  if (!window.confirm(warning)) return
  error.value = ''
  message.value = ''
  deletingId.value = entry.id
  try {
    const { error: deleteError } = await supabase.from('personal_life_entries')
      .delete().eq('id', entry.id).eq('user_id', auth.user.id)
    if (deleteError) throw deleteError
    message.value = 'Record deleted.'
    await loadEntries()
  } catch (caught) {
    error.value = getErrorMessage(caught, 'Could not delete this record.')
  } finally {
    deletingId.value = null
  }
}

function statusLabel(status: EntryStatus) {
  return status.replace('_', ' ').replace(/\b\w/g, (letter) => letter.toLocaleUpperCase())
}

function parentTitle(parentId: string | null) {
  return entries.value.find((entry) => entry.id === parentId)?.title ?? 'Unassigned task'
}

function dateLabel(entry: LifeEntry) {
  if (entry.module === 'achievement') return entry.occurred_on ? `Achieved ${entry.occurred_on}` : ''
  if (entry.module === 'journal') return entry.occurred_on ?? ''
  if (entry.module === 'health') return entry.occurred_on ?? ''
  if (entry.module === 'relationship') return entry.occurred_on ? `Last noted ${entry.occurred_on}` : ''
  if (entry.module === 'skill') return entry.occurred_on ? `Since ${entry.occurred_on}` : ''
  if (entry.module === 'career' && entry.start_date) return `Since ${entry.start_date}${entry.target_date ? ` · until ${entry.target_date}` : ''}`
  if (entry.start_date && entry.target_date) return `${entry.start_date} – ${entry.target_date}`
  if (entry.target_date) return `Due ${entry.target_date}`
  return entry.start_date ? `Started ${entry.start_date}` : ''
}

function moodLabel(score: number | null) {
  if (!score) return ''
  const descriptions = ['', 'Very low', 'Low', 'Okay', 'Good', 'Very good']
  return descriptions[score]
}
</script>

<template>
  <div class="space-y-5">
    <div class="flex flex-wrap items-end justify-between gap-3">
      <div>
        <p class="text-sm text-slate-500">{{ route.path === '/journal' || route.path === '/relationships' || route.path === '/health' ? 'Personal life' : 'Growth & productivity' }}</p>
        <h2 class="mt-1 text-2xl font-semibold">{{ config.title }}</h2>
        <p class="mt-1 text-sm text-slate-500">{{ config.subtitle }}</p>
      </div>
      <div class="flex flex-wrap gap-2">
        <button v-for="module in config.modules" :key="module" class="inline-flex h-10 items-center gap-2 rounded-md bg-slate-900 px-4 text-sm font-medium text-white dark:bg-slate-100 dark:text-slate-950" @click="openCreate(module)">
          <Plus :size="16" /> {{ config.addLabels[module] ?? `Add ${singularLabel(module).toLocaleLowerCase()}` }}
        </button>
      </div>
    </div>

    <p v-if="error" role="alert" class="rounded-md bg-red-50 px-3 py-2 text-sm text-red-700 dark:bg-red-950 dark:text-red-300">{{ error }}</p>
    <p v-if="message" role="status" class="text-sm text-emerald-700 dark:text-emerald-400">{{ message }}</p>
    <p v-if="route.path === '/health'" class="rounded-md bg-sky-50 px-3 py-2 text-sm text-sky-900 dark:bg-sky-950 dark:text-sky-200">Your wellness notes are private to your account. This log is for personal tracking, not medical advice.</p>

    <section class="grid gap-3 sm:grid-cols-3">
      <article class="rounded-lg border border-slate-200 bg-white p-4 dark:border-slate-800 dark:bg-slate-900">
        <p class="text-sm text-slate-500">Records</p><p class="mt-2 text-2xl font-semibold">{{ entries.length }}</p>
      </article>
      <article class="rounded-lg border border-slate-200 bg-white p-4 dark:border-slate-800 dark:bg-slate-900">
        <p class="text-sm text-slate-500">Active</p><p class="mt-2 text-2xl font-semibold">{{ activeEntries.length }}</p>
      </article>
      <article class="rounded-lg border border-slate-200 bg-white p-4 dark:border-slate-800 dark:bg-slate-900">
        <p class="text-sm text-slate-500">Completed</p><p class="mt-2 text-2xl font-semibold">{{ completedEntries.length }}</p>
      </article>
    </section>

    <section v-if="formOpen" role="dialog" aria-modal="true" aria-labelledby="life-entry-heading" class="rounded-lg border border-slate-200 bg-white p-5 dark:border-slate-800 dark:bg-slate-900">
      <div class="flex items-center justify-between">
        <h3 id="life-entry-heading" class="font-semibold">{{ formTitle }}</h3>
        <button aria-label="Close form" class="rounded p-1 hover:bg-slate-100 dark:hover:bg-slate-800" @click="formOpen = false"><X :size="18" /></button>
      </div>
      <form class="mt-4 grid gap-4 sm:grid-cols-2 lg:grid-cols-3" @submit.prevent="saveEntry">
        <label class="text-sm font-medium">Title
          <input v-model="form.title" required maxlength="180" :placeholder="singularLabel(form.module)" class="mt-1 h-10 w-full rounded-md border border-slate-300 px-3 dark:border-slate-700 dark:bg-slate-950" />
        </label>
        <label class="text-sm font-medium">{{ form.module === 'relationship' ? 'Relationship' : form.module === 'career' ? 'Role or area' : 'Category' }}
          <input v-model="form.category" maxlength="100" :placeholder="categoryPlaceholder(form.module)" class="mt-1 h-10 w-full rounded-md border border-slate-300 px-3 dark:border-slate-700 dark:bg-slate-950" />
        </label>
        <label v-if="form.module === 'task'" class="text-sm font-medium">Project
          <select v-model="form.parent_id" class="mt-1 h-10 w-full rounded-md border border-slate-300 bg-white px-3 dark:border-slate-700 dark:bg-slate-950">
            <option value="">Unassigned</option>
            <option v-for="project in projectEntries" :key="project.id" :value="project.id">{{ project.title }}</option>
          </select>
        </label>
        <label v-if="['achievement', 'skill', 'journal', 'relationship', 'health'].includes(form.module)" class="text-sm font-medium">
          {{ form.module === 'achievement' ? 'Achieved on' : form.module === 'skill' ? 'Started on' : form.module === 'relationship' ? 'Date noted' : 'Date' }}
          <input v-model="form.occurred_on" type="date" class="mt-1 h-10 w-full rounded-md border border-slate-300 px-3 dark:border-slate-700 dark:bg-slate-950" />
        </label>
        <label v-if="['education', 'career', 'project'].includes(form.module)" class="text-sm font-medium">Start date
          <input v-model="form.start_date" type="date" class="mt-1 h-10 w-full rounded-md border border-slate-300 px-3 dark:border-slate-700 dark:bg-slate-950" />
        </label>
        <label v-if="['education', 'career', 'project', 'task'].includes(form.module)" class="text-sm font-medium">{{ form.module === 'career' ? 'End date' : 'Target / due date' }}
          <input v-model="form.target_date" type="date" class="mt-1 h-10 w-full rounded-md border border-slate-300 px-3 dark:border-slate-700 dark:bg-slate-950" />
        </label>
        <label v-if="showPriority" class="text-sm font-medium">Priority
          <select v-model="form.priority" class="mt-1 h-10 w-full rounded-md border border-slate-300 bg-white px-3 dark:border-slate-700 dark:bg-slate-950">
            <option value="low">Low</option><option value="medium">Medium</option><option value="high">High</option>
          </select>
        </label>
        <label v-if="showStatus" class="text-sm font-medium">Status
          <select v-model="form.status" class="mt-1 h-10 w-full rounded-md border border-slate-300 bg-white px-3 dark:border-slate-700 dark:bg-slate-950">
            <option value="planned">Planned</option><option value="active">Active</option><option value="in_progress">In progress</option><option value="completed">Completed</option><option value="paused">Paused</option><option value="archived">Archived</option>
          </select>
        </label>
        <label v-if="showProgress" class="text-sm font-medium">Progress: {{ form.status === 'completed' ? 100 : form.progress_percent }}%
          <input v-model="form.progress_percent" type="range" min="0" max="100" step="1" :disabled="form.status === 'completed'" class="mt-3 block w-full accent-slate-900 disabled:opacity-50 dark:accent-slate-100" />
        </label>
        <label v-if="showMood" class="text-sm font-medium">{{ form.module === 'health' ? 'Wellness rating' : 'Mood' }}
          <select v-model="form.mood" class="mt-1 h-10 w-full rounded-md border border-slate-300 bg-white px-3 dark:border-slate-700 dark:bg-slate-950">
            <option value="">Not recorded</option><option value="1">1 · Very low</option><option value="2">2 · Low</option><option value="3">3 · Okay</option><option value="4">4 · Good</option><option value="5">5 · Very good</option>
          </select>
        </label>
        <label v-if="form.module === 'journal'" class="text-sm font-medium">Tags
          <input v-model="form.tags" maxlength="500" placeholder="Comma-separated tags" class="mt-1 h-10 w-full rounded-md border border-slate-300 px-3 dark:border-slate-700 dark:bg-slate-950" />
        </label>
        <label class="text-sm font-medium sm:col-span-2 lg:col-span-3">{{ form.module === 'journal' ? 'Journal entry' : form.module === 'health' ? 'Private wellness notes' : 'Notes / details' }}
          <textarea v-model="form.details" maxlength="12000" rows="5" class="mt-1 w-full rounded-md border border-slate-300 px-3 py-2 dark:border-slate-700 dark:bg-slate-950"></textarea>
        </label>
        <div class="flex gap-2 sm:col-span-2 lg:col-span-3">
          <button :disabled="saving" class="h-10 rounded-md bg-slate-900 px-4 text-sm text-white disabled:opacity-50 dark:bg-slate-100 dark:text-slate-950">{{ saving ? 'Saving…' : editing ? 'Save changes' : 'Save record' }}</button>
          <button type="button" class="h-10 rounded-md border border-slate-300 px-4 text-sm dark:border-slate-700" @click="formOpen = false">Cancel</button>
        </div>
      </form>
    </section>

    <section v-if="filterOptions.length" class="flex flex-wrap gap-2" :aria-label="`${config.title} filters`">
      <button v-for="option in filterOptions" :key="option.value" class="rounded-md border px-3 py-1.5 text-sm" :class="filter === option.value ? 'border-slate-900 bg-slate-900 text-white dark:border-slate-100 dark:bg-slate-100 dark:text-slate-950' : 'border-slate-300 dark:border-slate-700'" @click="filter = option.value">{{ option.label }}</button>
    </section>

    <p v-if="overdueEntries.length && route.path === '/projects'" class="text-sm text-amber-700 dark:text-amber-300">{{ overdueEntries.length }} project task{{ overdueEntries.length === 1 ? '' : 's' }} past the target date.</p>
    <p v-if="loading" role="status" class="text-sm text-slate-500">Loading {{ config.title.toLocaleLowerCase() }}…</p>
    <div v-else-if="!visibleEntries.length" class="rounded-lg border border-dashed border-slate-300 bg-white p-8 text-center dark:border-slate-700 dark:bg-slate-900">
      <p class="font-medium">Nothing here yet</p>
      <p class="mt-1 text-sm text-slate-500">{{ config.subtitle }}</p>
      <button class="mt-4 text-sm font-medium underline" @click="openCreate(filter !== 'all' ? filter : config.modules[0])">{{ config.addLabels[filter !== 'all' ? filter : config.modules[0]] }}</button>
    </div>
    <section v-else class="grid gap-4 lg:grid-cols-2">
      <article v-for="entry in visibleEntries" :key="entry.id" class="rounded-lg border border-slate-200 bg-white p-5 dark:border-slate-800 dark:bg-slate-900">
        <div class="flex items-start justify-between gap-3">
          <div class="min-w-0">
            <div class="flex flex-wrap items-center gap-2">
              <span v-if="config.modules.length > 1" class="text-xs font-medium uppercase tracking-wide text-slate-500">{{ singularLabel(entry.module) }}</span>
              <h3 class="font-semibold">{{ entry.title }}</h3>
              <span v-if="entry.status !== 'active'" class="rounded-full bg-slate-100 px-2 py-0.5 text-xs text-slate-600 dark:bg-slate-800 dark:text-slate-300">{{ statusLabel(entry.status) }}</span>
            </div>
            <p class="mt-1 text-sm text-slate-500">{{ entry.category }}<span v-if="entry.priority"> · {{ entry.priority }} priority</span><span v-if="dateLabel(entry)"> · {{ dateLabel(entry) }}</span><span v-if="entry.module === 'task'"> · {{ parentTitle(entry.parent_id) }}</span></p>
          </div>
          <span v-if="entry.mood" class="shrink-0 rounded bg-slate-100 px-2 py-1 text-xs text-slate-600 dark:bg-slate-800 dark:text-slate-300">{{ moodLabel(entry.mood) }}</span>
        </div>
        <p v-if="entry.details" class="mt-3 whitespace-pre-wrap text-sm text-slate-600 dark:text-slate-300">{{ entry.details }}</p>
        <div v-if="entry.tags.length" class="mt-3 flex flex-wrap gap-1.5">
          <span v-for="tag in entry.tags" :key="tag" class="rounded-full bg-slate-100 px-2 py-0.5 text-xs text-slate-600 dark:bg-slate-800 dark:text-slate-300">{{ tag }}</span>
        </div>
        <div v-if="entry.progress_percent !== null" class="mt-4">
          <div class="mb-1.5 flex justify-between text-xs text-slate-500"><span>Progress</span><span>{{ entry.progress_percent }}%</span></div>
          <div class="h-2 overflow-hidden rounded-full bg-slate-100 dark:bg-slate-800" role="progressbar" :aria-valuenow="entry.progress_percent" aria-valuemin="0" aria-valuemax="100" :aria-label="`${entry.title} progress`">
            <div class="h-full rounded-full bg-slate-900 transition-[width] dark:bg-slate-100" :style="{ width: `${entry.progress_percent}%` }"></div>
          </div>
        </div>
        <div class="mt-4 flex flex-wrap items-center gap-3 text-sm">
          <button class="underline" @click="openEdit(entry)">Edit</button>
          <button v-if="entry.status !== 'completed' && ['education', 'skill', 'career', 'project', 'task'].includes(entry.module)" class="inline-flex items-center gap-1 font-medium text-emerald-700 underline dark:text-emerald-400" @click="completeEntry(entry)"><Check :size="15" /> Complete</button>
          <button :disabled="deletingId === entry.id" class="text-red-600 underline disabled:opacity-50" @click="deleteEntry(entry)">{{ deletingId === entry.id ? 'Deleting…' : 'Delete' }}</button>
        </div>
      </article>
    </section>
  </div>
</template>
