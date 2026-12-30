<script setup lang="ts">
import { ref } from 'vue'
import { supabase } from '../lib/supabase'
import { useAuthStore } from '../stores/auth'

const auth = useAuthStore()
const message = ref('')

async function changePassword() {
  if (!supabase) {
    message.value = 'Configure Supabase to manage account security.'
    return
  }
  const password = window.prompt('Enter a new password (minimum 8 characters):')
  if (!password || password.length < 8) return
  const { error } = await supabase.auth.updateUser({ password })
  message.value = error ? error.message : 'Password updated.'
}

async function signOutEverywhere() {
  if (!supabase) return
  await supabase.auth.signOut({ scope: 'global' })
  await auth.signOut()
}
</script>

<template>
  <section class="max-w-3xl space-y-4">
    <article class="rounded-lg border border-slate-200 bg-white p-6 dark:border-slate-800 dark:bg-slate-900">
      <h2 class="text-xl font-semibold">Security</h2>
      <p class="mt-1 text-sm text-slate-500">Protect account access and active sessions.</p>
    </article>
    <article class="rounded-lg border border-slate-200 bg-white p-6 dark:border-slate-800 dark:bg-slate-900">
      <h3 class="font-semibold">Password</h3>
      <p class="mt-1 text-sm text-slate-500">Use a unique password for this personal record system.</p>
      <button class="mt-4 h-10 rounded-md border border-slate-300 px-4 text-sm dark:border-slate-700" @click="changePassword">Change password</button>
    </article>
    <article class="rounded-lg border border-slate-200 bg-white p-6 dark:border-slate-800 dark:bg-slate-900">
      <h3 class="font-semibold">Sessions</h3>
      <p class="mt-1 text-sm text-slate-500">Sign out from this device and every other active session.</p>
      <button class="mt-4 h-10 rounded-md border border-slate-300 px-4 text-sm dark:border-slate-700" @click="signOutEverywhere">Sign out everywhere</button>
    </article>
    <p v-if="message" class="text-sm text-slate-500">{{ message }}</p>
  </section>
</template>
