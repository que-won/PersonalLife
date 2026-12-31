<script setup lang="ts">
import { ref } from 'vue'
import { useRouter } from 'vue-router'
import { useAuthStore } from '../stores/auth'

const router = useRouter()
const auth = useAuthStore()
const mode = ref<'signin' | 'signup'>('signin')
const email = ref('')
const password = ref('')
const displayName = ref('')
const confirmPassword = ref('')
const error = ref('')
const notice = ref('')

async function submit() {
  error.value = ''
  notice.value = ''
  try {
    if (mode.value === 'signin') {
      await auth.signIn(email.value, password.value)
      await router.replace('/dashboard')
      return
    }
    if (password.value !== confirmPassword.value) {
      error.value = 'Passwords do not match.'
      return
    }
    const signedIn = await auth.signUp(email.value, password.value, displayName.value.trim())
    if (signedIn) await router.replace('/dashboard')
    else notice.value = 'Check your email to confirm your account, then sign in.'
  } catch (caught) {
    error.value = caught instanceof Error ? caught.message : 'Authentication failed.'
  }
}

function switchMode() {
  mode.value = mode.value === 'signin' ? 'signup' : 'signin'
  error.value = ''
  notice.value = ''
}
</script>

<template>
  <main class="grid min-h-screen place-items-center bg-slate-100 px-4 dark:bg-slate-950">
    <section class="w-full max-w-md rounded-xl border border-slate-200 bg-white p-6 shadow-sm dark:border-slate-800 dark:bg-slate-900">
      <div class="mb-8 text-center">
        <div class="mx-auto grid h-11 w-11 place-items-center rounded-lg bg-slate-900 text-sm font-bold text-white dark:bg-slate-100 dark:text-slate-950">ML</div>
        <h1 class="mt-4 text-2xl font-semibold">MyLife System</h1>
        <p class="mt-1 text-sm text-slate-500">Every Goal. Every Milestone. Every Chapter.</p>
      </div>
      <form class="space-y-4" @submit.prevent="submit">
        <div v-if="mode === 'signup'">
          <label class="mb-1 block text-sm font-medium" for="name">Name</label>
          <input id="name" v-model="displayName" required autocomplete="name" maxlength="100" class="h-10 w-full rounded-md border border-slate-300 px-3 outline-none focus:border-slate-600 dark:border-slate-700 dark:bg-slate-950" />
        </div>
        <div>
          <label class="mb-1 block text-sm font-medium" for="email">Email</label>
          <input id="email" v-model="email" type="email" required autocomplete="email" class="h-10 w-full rounded-md border border-slate-300 px-3 outline-none focus:border-slate-600 dark:border-slate-700 dark:bg-slate-950" />
        </div>
        <div>
          <label class="mb-1 block text-sm font-medium" for="password">Password</label>
          <input id="password" v-model="password" type="password" required minlength="8" :autocomplete="mode === 'signin' ? 'current-password' : 'new-password'" class="h-10 w-full rounded-md border border-slate-300 px-3 outline-none focus:border-slate-600 dark:border-slate-700 dark:bg-slate-950" />
        </div>
        <div v-if="mode === 'signup'">
          <label class="mb-1 block text-sm font-medium" for="confirm-password">Confirm password</label>
          <input id="confirm-password" v-model="confirmPassword" type="password" required minlength="8" autocomplete="new-password" class="h-10 w-full rounded-md border border-slate-300 px-3 outline-none focus:border-slate-600 dark:border-slate-700 dark:bg-slate-950" />
        </div>
        <p v-if="error" class="rounded-md bg-red-50 px-3 py-2 text-sm text-red-700 dark:bg-red-950 dark:text-red-300">{{ error }}</p>
        <p v-if="notice" role="status" class="rounded-md bg-emerald-50 px-3 py-2 text-sm text-emerald-700 dark:bg-emerald-950 dark:text-emerald-300">{{ notice }}</p>
        <button :disabled="auth.loading" class="h-10 w-full rounded-md bg-slate-900 text-sm font-medium text-white disabled:opacity-60 dark:bg-slate-100 dark:text-slate-950">
          {{ auth.loading ? 'Please wait...' : mode === 'signin' ? 'Sign in' : 'Create account' }}
        </button>
      </form>
      <button type="button" class="mt-5 w-full text-center text-sm text-slate-500 hover:text-slate-900 dark:hover:text-slate-100" @click="switchMode">
        {{ mode === 'signin' ? 'Create an account' : 'Already have an account? Sign in' }}
      </button>
    </section>
  </main>
</template>
