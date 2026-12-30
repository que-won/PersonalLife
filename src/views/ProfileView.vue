<script setup lang="ts">
import { onMounted, ref } from 'vue'
import { supabase } from '../lib/supabase'
import { useAuthStore } from '../stores/auth'

const auth = useAuthStore()
const displayName = ref('')
const timezone = ref('Africa/Monrovia')
const defaultCurrency = ref<'USD' | 'LRD'>('USD')
const saving = ref(false)
const message = ref('')

onMounted(async () => {
  displayName.value = String(auth.user?.user_metadata?.display_name ?? '')
  if (!supabase || !auth.user) return
  const { data } = await supabase.from('profiles').select('*').eq('id', auth.user.id).maybeSingle()
  if (data) {
    displayName.value = data.display_name ?? displayName.value
    timezone.value = data.timezone ?? timezone.value
    defaultCurrency.value = data.default_currency ?? defaultCurrency.value
  }
})

async function save() {
  if (!supabase || !auth.user) {
    message.value = 'Configure Supabase to persist profile records.'
    return
  }
  saving.value = true
  message.value = ''
  const { error } = await supabase.from('profiles').upsert({
    id: auth.user.id,
    display_name: displayName.value,
    timezone: timezone.value,
    default_currency: defaultCurrency.value,
  })
  message.value = error ? error.message : 'Profile saved.'
  saving.value = false
}
</script>

<template>
  <section class="max-w-3xl rounded-lg border border-slate-200 bg-white p-6 dark:border-slate-800 dark:bg-slate-900">
    <h2 class="text-xl font-semibold">Personal profile</h2>
    <p class="mt-1 text-sm text-slate-500">Identity and regional preferences for this account.</p>
    <form class="mt-6 grid gap-5 sm:grid-cols-2" @submit.prevent="save">
      <label class="space-y-1 text-sm font-medium sm:col-span-2">
        <span>Display name</span>
        <input v-model="displayName" class="mt-1 h-10 w-full rounded-md border border-slate-300 px-3 dark:border-slate-700 dark:bg-slate-950" />
      </label>
      <label class="space-y-1 text-sm font-medium">
        <span>Time zone</span>
        <select v-model="timezone" class="mt-1 h-10 w-full rounded-md border border-slate-300 px-3 dark:border-slate-700 dark:bg-slate-950">
          <option>Africa/Monrovia</option><option>UTC</option>
        </select>
      </label>
      <label class="space-y-1 text-sm font-medium">
        <span>Default currency</span>
        <select v-model="defaultCurrency" class="mt-1 h-10 w-full rounded-md border border-slate-300 px-3 dark:border-slate-700 dark:bg-slate-950">
          <option value="USD">USD</option><option value="LRD">LRD</option>
        </select>
      </label>
      <div class="sm:col-span-2">
        <p v-if="message" class="mb-3 text-sm text-slate-500">{{ message }}</p>
        <button :disabled="saving" class="h-10 rounded-md bg-slate-900 px-4 text-sm font-medium text-white dark:bg-slate-100 dark:text-slate-950">
          {{ saving ? 'Saving...' : 'Save profile' }}
        </button>
      </div>
    </form>
  </section>
</template>
