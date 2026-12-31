<script setup lang="ts">
import { onMounted } from 'vue'
import { usePreferencesStore } from '../stores/preferences'

const preferences = usePreferencesStore()
onMounted(() => preferences.load())

const save = () => preferences.save()
</script>

<template>
  <section class="max-w-3xl rounded-lg border border-slate-200 bg-white p-6 dark:border-slate-800 dark:bg-slate-900">
    <h2 class="text-xl font-semibold">Settings</h2>
    <p class="mt-1 text-sm text-slate-500">Preferences are saved to your private account.</p>
    <p v-if="preferences.loading" role="status" class="mt-5 text-sm text-slate-500">Loading settings…</p>
    <div v-else class="mt-6 space-y-5">
      <label class="flex items-center justify-between border-b border-slate-100 pb-5 text-sm dark:border-slate-800">
        <span><strong class="block">Appearance</strong><small class="text-slate-500">Choose light or dark mode</small></span>
        <select v-model="preferences.theme" class="h-9 rounded-md border border-slate-300 bg-white px-2 dark:border-slate-700 dark:bg-slate-950">
          <option value="light">Light</option><option value="dark">Dark</option>
        </select>
      </label>
      <label class="flex items-center justify-between border-b border-slate-100 pb-5 text-sm dark:border-slate-800">
        <span><strong class="block">Notifications</strong><small class="text-slate-500">Enable reminders and account notices</small></span>
        <input v-model="preferences.notifications" type="checkbox" class="h-4 w-4" />
      </label>
      <label class="flex items-center justify-between border-b border-slate-100 pb-5 text-sm dark:border-slate-800">
        <span><strong class="block">Module navigation</strong><small class="text-slate-500">Show finance, growth, and personal sections in the sidebar</small></span>
        <input v-model="preferences.moduleNavigation" type="checkbox" class="h-4 w-4" />
      </label>
      <p v-if="preferences.error" role="alert" class="text-sm text-red-600">{{ preferences.error }}</p>
      <p v-if="preferences.message" role="status" class="text-sm text-emerald-700 dark:text-emerald-400">{{ preferences.message }}</p>
      <button :disabled="preferences.saving" class="h-10 rounded-md bg-slate-900 px-4 text-sm font-medium text-white disabled:opacity-60 dark:bg-slate-100 dark:text-slate-950" @click="save">{{ preferences.saving ? 'Saving…' : 'Save settings' }}</button>
    </div>
  </section>
</template>
