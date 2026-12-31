<script setup lang="ts">
import { onMounted, ref } from 'vue'
import { supabase } from '../lib/supabase'
import { useAuthStore } from '../stores/auth'

const auth = useAuthStore()
const displayName = ref('')
const timezone = ref('Africa/Monrovia')
const defaultCurrency = ref<'USD' | 'LRD'>('USD')
const saving = ref(false)
const loading = ref(true)
const error = ref('')
const message = ref('')

onMounted(async () => {
  displayName.value = String(auth.user?.user_metadata?.display_name ?? '')
  if (!supabase || !auth.user) {
    loading.value = false
    return
  }
  try {
    const { data, error: loadError } = await supabase
      .from('profiles')
      .select('display_name, timezone, default_currency')
      .eq('id', auth.user.id)
      .maybeSingle()
    if (loadError) throw loadError
    if (data) {
      displayName.value = data.display_name ?? displayName.value
      timezone.value = data.timezone ?? timezone.value
      defaultCurrency.value = data.default_currency ?? defaultCurrency.value
    }
  } catch (caught) {
    error.value = caught instanceof Error ? caught.message : 'Could not load profile.'
  } finally {
    loading.value = false
  }
})

async function save() {
  error.value = ''
  message.value = ''
  if (!supabase || !auth.user) {
    error.value = 'Sign in with a configured Supabase project to save your profile.'
    return
  }
  saving.value = true
  try {
    const { error: saveError } = await supabase.from('profiles').upsert({
      id: auth.user.id,
      display_name: displayName.value.trim(),
      timezone: timezone.value,
      default_currency: defaultCurrency.value,
    })
    if (saveError) throw saveError
    message.value = 'Profile saved.'
  } catch (caught) {
    error.value = caught instanceof Error ? caught.message : 'Could not save profile.'
  } finally {
    saving.value = false
  }
}
</script>

<template>
  <section class="max-w-3xl rounded-lg border border-slate-200 bg-white p-6 dark:border-slate-800 dark:bg-slate-900">
    <h2 class="text-xl font-semibold">Personal profile</h2>
    <p class="mt-1 text-sm text-slate-500">Identity and regional preferences for this account.</p>
    <p v-if="loading" role="status" class="mt-5 text-sm text-slate-500">Loading profile…</p>
    <form v-else class="mt-6 grid gap-5 sm:grid-cols-2" @submit.prevent="save">
      <label class="space-y-1 text-sm font-medium sm:col-span-2">
        <span>Display name</span>
        <input v-model="displayName" required maxlength="100" class="mt-1 h-10 w-full rounded-md border border-slate-300 px-3 dark:border-slate-700 dark:bg-slate-950" />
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
        <p v-if="error" role="alert" class="mb-3 text-sm text-red-600">{{ error }}</p>
        <p v-if="message" role="status" class="mb-3 text-sm text-emerald-700 dark:text-emerald-400">{{ message }}</p>
        <button :disabled="saving" class="h-10 rounded-md bg-slate-900 px-4 text-sm font-medium text-white disabled:opacity-60 dark:bg-slate-100 dark:text-slate-950">
          {{ saving ? 'Saving...' : 'Save profile' }}
        </button>
      </div>
    </form>
  </section>
</template>
