<script setup lang="ts">
import { computed, onMounted, ref } from 'vue'
import { RouterLink } from 'vue-router'
import { ArrowRight, CircleDollarSign, Clock3, UserRound } from '@lucide/vue'
import { supabase } from '../lib/supabase'
import { useAuthStore } from '../stores/auth'

type Activity = {
  id: string
  action: string
  entity_type: string
  created_at: string
}

const auth = useAuthStore()
const loading = ref(true)
const error = ref('')
const displayName = ref('')
const activity = ref<Activity[]>([])
const currentDate = new Intl.DateTimeFormat('en', {
  dateStyle: 'full',
  timeZone: 'Africa/Monrovia',
}).format(new Date())

const greetingName = computed(() =>
  displayName.value || String(auth.user?.user_metadata?.display_name ?? '') || 'there',
)

onMounted(loadDashboard)

async function loadDashboard() {
  loading.value = true
  error.value = ''
  if (!supabase || !auth.user) {
    error.value = 'Sign in to load your personal dashboard.'
    loading.value = false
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
  } catch (caught) {
    error.value = caught instanceof Error ? caught.message : 'Could not load dashboard records.'
  } finally {
    loading.value = false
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
      <button class="h-9 rounded-md border border-slate-200 px-3 text-sm hover:bg-white dark:border-slate-700 dark:hover:bg-slate-900" @click="loadDashboard">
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
        <p class="mt-3 text-sm text-slate-500">
          No financial records have been added yet. Dashboard totals will show actual records once transaction management is available.
        </p>
        <RouterLink to="/transactions" class="mt-4 inline-flex items-center gap-1 text-sm font-medium underline">
          Open transactions <ArrowRight :size="14" />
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
