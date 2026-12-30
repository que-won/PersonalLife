<script setup lang="ts">
import { ref } from 'vue'
import { supabase } from '../lib/supabase'
import { useAuthStore } from '../stores/auth'

const auth = useAuthStore()
const notifications = ref(true)
const moduleVisibility = ref(true)
const message = ref('')

async function save() {
  if (!supabase || !auth.user) {
    message.value = 'Configure Supabase to persist settings.'
    return
  }
  const { error } = await supabase.from('user_settings').upsert({
    user_id: auth.user.id,
    notification_preferences: { enabled: notifications.value },
    module_visibility: { all: moduleVisibility.value },
  })
  message.value = error ? error.message : 'Settings saved.'
}
</script>

<template>
  <section class="max-w-3xl rounded-lg border border-slate-200 bg-white p-6 dark:border-slate-800 dark:bg-slate-900">
    <h2 class="text-xl font-semibold">Settings</h2>
    <div class="mt-6 space-y-5">
      <label class="flex items-center justify-between border-b border-slate-100 pb-5 text-sm dark:border-slate-800">
        <span><strong class="block">Notifications</strong><small class="text-slate-500">Enable reminders and account notices</small></span>
        <input v-model="notifications" type="checkbox" class="h-4 w-4" />
      </label>
      <label class="flex items-center justify-between border-b border-slate-100 pb-5 text-sm dark:border-slate-800">
        <span><strong class="block">Module visibility</strong><small class="text-slate-500">Show standard modules in the sidebar</small></span>
        <input v-model="moduleVisibility" type="checkbox" class="h-4 w-4" />
      </label>
      <p v-if="message" class="text-sm text-slate-500">{{ message }}</p>
      <button class="h-10 rounded-md bg-slate-900 px-4 text-sm font-medium text-white dark:bg-slate-100 dark:text-slate-950" @click="save">Save settings</button>
    </div>
  </section>
</template>
