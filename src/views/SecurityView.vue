<script setup lang="ts">
import { onMounted, ref } from 'vue'
import { useRouter } from 'vue-router'
import { supabase } from '../lib/supabase'
import { useAuthStore } from '../stores/auth'

const auth = useAuthStore()
const router = useRouter()
const password = ref('')
const confirmPassword = ref('')
const loading = ref(false)
const error = ref('')
const message = ref('')
const factors = ref<Array<{ id: string; friendly_name?: string; status: string }>>([])
const totpEnrollment = ref<{ id: string; qrCode: string; secret: string } | null>(null)
const verificationCode = ref('')
const mfaLoading = ref(false)

const verifiedFactors = () => factors.value.filter((factor) => factor.status === 'verified')

onMounted(loadFactors)

async function loadFactors() {
  if (!supabase) return
  const { data, error: factorError } = await supabase.auth.mfa.listFactors()
  if (factorError) {
    error.value = factorError.message
    return
  }
  factors.value = data.totp
}

async function changePassword() {
  error.value = ''
  message.value = ''
  if (!supabase) {
    error.value = 'Supabase is not configured.'
    return
  }
  if (password.value.length < 8) {
    error.value = 'Use at least 8 characters for your password.'
    return
  }
  if (password.value !== confirmPassword.value) {
    error.value = 'Passwords do not match.'
    return
  }
  loading.value = true
  try {
    const { error: updateError } = await supabase.auth.updateUser({ password: password.value })
    if (updateError) throw updateError
    password.value = ''
    confirmPassword.value = ''
    message.value = 'Password updated.'
  } catch (caught) {
    error.value = caught instanceof Error ? caught.message : 'Could not update password.'
  } finally {
    loading.value = false
  }
}

async function beginMfaSetup() {
  error.value = ''
  if (!supabase) {
    error.value = 'Supabase is not configured.'
    return
  }
  mfaLoading.value = true
  try {
    const { data, error: enrollError } = await supabase.auth.mfa.enroll({
      factorType: 'totp',
      friendlyName: 'MyLife System authenticator',
    })
    if (enrollError) throw enrollError
    totpEnrollment.value = { id: data.id, qrCode: data.totp.qr_code, secret: data.totp.secret }
  } catch (caught) {
    error.value = caught instanceof Error ? caught.message : 'Could not begin authenticator setup.'
  } finally {
    mfaLoading.value = false
  }
}

async function verifyMfaSetup() {
  if (!supabase || !totpEnrollment.value) return
  error.value = ''
  mfaLoading.value = true
  try {
    const { data: challenge, error: challengeError } = await supabase.auth.mfa.challenge({
      factorId: totpEnrollment.value.id,
    })
    if (challengeError) throw challengeError
    const { error: verifyError } = await supabase.auth.mfa.verify({
      factorId: totpEnrollment.value.id,
      challengeId: challenge.id,
      code: verificationCode.value.trim(),
    })
    if (verifyError) throw verifyError
    totpEnrollment.value = null
    verificationCode.value = ''
    message.value = 'Two-factor authentication enabled.'
    await loadFactors()
  } catch (caught) {
    error.value = caught instanceof Error ? caught.message : 'Could not verify the authenticator code.'
  } finally {
    mfaLoading.value = false
  }
}

async function disableMfa(factorId: string) {
  if (!supabase || !window.confirm('Turn off two-factor authentication for this factor?')) return
  error.value = ''
  mfaLoading.value = true
  try {
    const { error: unenrollError } = await supabase.auth.mfa.unenroll({ factorId })
    if (unenrollError) throw unenrollError
    message.value = 'Two-factor authentication disabled.'
    await loadFactors()
  } catch (caught) {
    error.value = caught instanceof Error ? caught.message : 'Could not disable two-factor authentication.'
  } finally {
    mfaLoading.value = false
  }
}

async function signOutEverywhere() {
  error.value = ''
  try {
    await auth.signOut('global')
    await router.replace('/auth')
  } catch (caught) {
    error.value = caught instanceof Error ? caught.message : 'Could not sign out of all sessions.'
  }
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
      <p class="mt-1 text-sm text-slate-500">Choose a unique password with at least 8 characters.</p>
      <form class="mt-4 grid gap-3 sm:grid-cols-2" @submit.prevent="changePassword">
        <label class="text-sm">New password<input v-model="password" type="password" required minlength="8" autocomplete="new-password" class="mt-1 h-10 w-full rounded-md border border-slate-300 px-3 dark:border-slate-700 dark:bg-slate-950" /></label>
        <label class="text-sm">Confirm password<input v-model="confirmPassword" type="password" required minlength="8" autocomplete="new-password" class="mt-1 h-10 w-full rounded-md border border-slate-300 px-3 dark:border-slate-700 dark:bg-slate-950" /></label>
        <button :disabled="loading" class="h-10 w-fit rounded-md border border-slate-300 px-4 text-sm disabled:opacity-50 dark:border-slate-700">{{ loading ? 'Updating…' : 'Update password' }}</button>
      </form>
    </article>
    <article class="rounded-lg border border-slate-200 bg-white p-6 dark:border-slate-800 dark:bg-slate-900">
      <h3 class="font-semibold">Two-factor authentication</h3>
      <p class="mt-1 text-sm text-slate-500">Protect sign-in with a time-based authenticator app.</p>
      <ul v-if="verifiedFactors().length" class="mt-4 space-y-2">
        <li v-for="factor in verifiedFactors()" :key="factor.id" class="flex items-center justify-between rounded-md border border-slate-200 p-3 text-sm dark:border-slate-700">
          <span>{{ factor.friendly_name || 'Authenticator app' }} · enabled</span>
          <button :disabled="mfaLoading" class="text-red-600 disabled:opacity-50" @click="disableMfa(factor.id)">Remove</button>
        </li>
      </ul>
      <div v-if="totpEnrollment" class="mt-4 max-w-md space-y-3 rounded-md border border-slate-200 p-4 dark:border-slate-700">
        <p class="text-sm">Scan the QR code with your authenticator app. If you cannot scan it, enter this secret manually:</p>
        <img :src="totpEnrollment.qrCode" alt="Authenticator enrollment QR code" class="h-48 w-48 bg-white p-2" />
        <code class="block break-all">{{ totpEnrollment.secret }}</code>
        <form class="flex gap-2" @submit.prevent="verifyMfaSetup">
          <input v-model="verificationCode" required inputmode="numeric" pattern="[0-9]{6}" maxlength="6" autocomplete="one-time-code" aria-label="Six-digit authenticator code" placeholder="6-digit code" class="h-10 min-w-0 flex-1 rounded-md border border-slate-300 px-3 dark:border-slate-700 dark:bg-slate-950" />
          <button :disabled="mfaLoading" class="h-10 rounded-md bg-slate-900 px-4 text-sm text-white disabled:opacity-50 dark:bg-slate-100 dark:text-slate-950">Verify</button>
        </form>
      </div>
      <button v-else-if="!verifiedFactors().length" :disabled="mfaLoading" class="mt-4 h-10 rounded-md border border-slate-300 px-4 text-sm disabled:opacity-50 dark:border-slate-700" @click="beginMfaSetup">{{ mfaLoading ? 'Please wait…' : 'Set up authenticator' }}</button>
    </article>
    <article class="rounded-lg border border-slate-200 bg-white p-6 dark:border-slate-800 dark:bg-slate-900">
      <h3 class="font-semibold">Sessions</h3>
      <p class="mt-1 text-sm text-slate-500">Sign out from this device and every other active session.</p>
      <button class="mt-4 h-10 rounded-md border border-slate-300 px-4 text-sm dark:border-slate-700" @click="signOutEverywhere">Sign out everywhere</button>
    </article>
    <p v-if="error" role="alert" class="text-sm text-red-600">{{ error }}</p>
    <p v-if="message" role="status" class="text-sm text-emerald-700 dark:text-emerald-400">{{ message }}</p>
  </section>
</template>
