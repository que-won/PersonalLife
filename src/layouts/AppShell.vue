<script setup lang="ts">
import { computed, onMounted, ref, watch } from 'vue'
import { RouterLink, RouterView, useRoute, useRouter } from 'vue-router'
import {
  LayoutDashboard, Route, CalendarDays, Bell, Landmark, ReceiptText, WalletCards,
  PiggyBank, Scale, HandCoins, TrendingUp, Target, Trophy, GraduationCap,
  BriefcaseBusiness, CheckSquare, HeartPulse, NotebookPen, Users, Settings, Shield,
  Menu, Search, Moon, Sun, ChevronLeft, ChevronRight, Plus, LogOut, UserRound,
} from '@lucide/vue'
import { useAuthStore } from '../stores/auth'
import { usePreferencesStore } from '../stores/preferences'

const route = useRoute()
const router = useRouter()
const auth = useAuthStore()
const preferences = usePreferencesStore()
const collapsed = ref(false)
const mobileOpen = ref(false)
const searchTerm = ref('')
const searchOpen = ref(false)
const notificationsOpen = ref(false)
const actionsOpen = ref(false)
const profileOpen = ref(false)
const signingOut = ref(false)
const actionError = ref('')

const groups = [
  { title: 'Overview', items: [
    { label: 'Dashboard', path: '/dashboard', icon: LayoutDashboard },
    { label: 'Life Journey', path: '/life-journey', icon: Route },
    { label: 'Calendar', path: '/calendar', icon: CalendarDays },
    { label: 'Notifications', path: '/notifications', icon: Bell },
  ] },
  { title: 'Personal Finance', items: [
    { label: 'Financial Overview', path: '/finance', icon: Landmark },
    { label: 'Transactions', path: '/transactions', icon: ReceiptText },
    { label: 'Income', path: '/income', icon: TrendingUp },
    { label: 'Expenses', path: '/expenses', icon: ReceiptText },
    { label: 'Wallets & Accounts', path: '/wallets', icon: WalletCards },
    { label: 'Budgets', path: '/budgets', icon: Scale },
    { label: 'Savings', path: '/savings', icon: PiggyBank },
    { label: 'Debts & Receivables', path: '/debts', icon: HandCoins },
    { label: 'Receivables', path: '/receivables', icon: HandCoins },
    { label: 'Subscriptions', path: '/subscriptions', icon: ReceiptText },
    { label: 'Investments', path: '/investments', icon: TrendingUp },
  ] },
  { title: 'Growth & Productivity', items: [
    { label: 'Goals', path: '/goals', icon: Target },
    { label: 'Achievements', path: '/achievements', icon: Trophy },
    { label: 'Education & Skills', path: '/education', icon: GraduationCap },
    { label: 'Career', path: '/career', icon: BriefcaseBusiness },
    { label: 'Projects & Tasks', path: '/projects', icon: CheckSquare },
  ] },
  { title: 'Personal Life', items: [
    { label: 'Journal', path: '/journal', icon: NotebookPen },
    { label: 'Relationships', path: '/relationships', icon: Users },
    { label: 'Health & Wellness', path: '/health', icon: HeartPulse },
  ] },
  { title: 'Administration', items: [
    { label: 'Personal Profile', path: '/profile', icon: Users },
    { label: 'Settings', path: '/settings', icon: Settings },
    { label: 'Security', path: '/security', icon: Shield },
  ] },
]

const pageTitle = computed(() => {
  const match = groups.flatMap((group) => group.items).find((item) => item.path === route.path)
  return match?.label ?? 'MyLife'
})

const visibleGroups = computed(() => groups.filter((group) =>
  preferences.moduleNavigation || ['Overview', 'Administration'].includes(group.title),
))

const searchResults = computed(() => {
  const query = searchTerm.value.trim().toLocaleLowerCase()
  if (!query) return []
  return visibleGroups.value.flatMap((group) => group.items)
    .filter((item) => item.label.toLocaleLowerCase().includes(query))
    .slice(0, 7)
})

const userInitials = computed(() => {
  const name = String(auth.user?.user_metadata?.display_name ?? auth.user?.email ?? 'My Life')
  return name.split(/[\s@.]+/).filter(Boolean).slice(0, 2).map((part) => part[0]?.toUpperCase()).join('')
})

onMounted(async () => {
  collapsed.value = localStorage.getItem('mylife-sidebar-collapsed') === 'true'
  await preferences.load()
})

watch(route, () => {
  mobileOpen.value = false
  searchOpen.value = false
  notificationsOpen.value = false
  actionsOpen.value = false
  profileOpen.value = false
})

function toggleSidebar() {
  collapsed.value = !collapsed.value
  localStorage.setItem('mylife-sidebar-collapsed', String(collapsed.value))
}

async function toggleTheme() {
  preferences.applyTheme(preferences.theme === 'dark' ? 'light' : 'dark')
  const saved = await preferences.save()
  actionError.value = saved ? '' : preferences.error
}

async function signOut() {
  actionError.value = ''
  signingOut.value = true
  try {
    await auth.signOut()
    await router.replace('/auth')
  } catch (caught) {
    actionError.value = caught instanceof Error ? caught.message : 'Could not sign out.'
  } finally {
    signingOut.value = false
  }
}

function goTo(path: string) {
  searchTerm.value = ''
  router.push(path)
}
</script>

<template>
  <div class="min-h-screen bg-slate-50 text-slate-900 dark:bg-slate-950 dark:text-slate-100">
    <aside
      :class="[
        'fixed inset-y-0 left-0 z-40 flex flex-col border-r border-slate-200 bg-white transition-all dark:border-slate-800 dark:bg-slate-900',
        collapsed ? 'w-[72px]' : 'w-[248px]',
        mobileOpen ? 'translate-x-0' : '-translate-x-full lg:translate-x-0',
      ]"
    >
      <div class="flex h-16 items-center justify-between px-4">
        <RouterLink to="/dashboard" class="flex items-center gap-2 overflow-hidden font-semibold">
          <div class="grid h-9 w-9 shrink-0 place-items-center rounded-lg bg-slate-900 text-white dark:bg-slate-100 dark:text-slate-950">ML</div>
          <span v-if="!collapsed" class="whitespace-nowrap">MyLife System</span>
        </RouterLink>
        <button class="hidden rounded-md p-1.5 hover:bg-slate-100 dark:hover:bg-slate-800 lg:block" @click="toggleSidebar" :aria-label="collapsed ? 'Expand sidebar' : 'Collapse sidebar'">
          <ChevronRight v-if="collapsed" :size="18" />
          <ChevronLeft v-else :size="18" />
        </button>
      </div>

      <nav class="flex-1 overflow-y-auto px-3 pb-4">
        <div v-for="group in visibleGroups" :key="group.title" class="mt-3">
          <p v-if="!collapsed" class="mb-1 px-2 text-[10px] font-bold uppercase tracking-widest text-slate-400">{{ group.title }}</p>
          <RouterLink
            v-for="item in group.items"
            :key="item.path"
            :to="item.path"
            :title="collapsed ? item.label : undefined"
            :class="[
              'mb-1 flex h-9 items-center gap-3 rounded-md px-2.5 text-sm transition-colors',
              route.path === item.path
                ? 'bg-slate-900 text-white dark:bg-slate-100 dark:text-slate-950'
                : 'text-slate-600 hover:bg-slate-100 dark:text-slate-300 dark:hover:bg-slate-800',
            ]"
          >
            <component :is="item.icon" :size="17" class="shrink-0" />
            <span v-if="!collapsed" class="truncate">{{ item.label }}</span>
          </RouterLink>
        </div>
      </nav>
    </aside>
    <button v-if="mobileOpen" class="fixed inset-0 z-30 bg-slate-950/30 lg:hidden" aria-label="Close navigation" @click="mobileOpen = false"></button>

    <div :class="collapsed ? 'lg:pl-[72px]' : 'lg:pl-[248px]'">
      <header class="sticky top-0 z-30 flex h-16 items-center gap-3 border-b border-slate-200 bg-white/95 px-4 backdrop-blur dark:border-slate-800 dark:bg-slate-900/95 lg:px-6">
        <button class="rounded-md p-2 hover:bg-slate-100 dark:hover:bg-slate-800 lg:hidden" @click="mobileOpen = !mobileOpen" :aria-label="mobileOpen ? 'Close navigation' : 'Open navigation'">
          <Menu :size="20" />
        </button>
        <div>
          <p class="text-xs text-slate-400">MyLife /</p>
          <h1 class="text-sm font-semibold">{{ pageTitle }}</h1>
        </div>
        <div class="relative ml-auto hidden w-full max-w-[280px] md:block">
          <Search :size="16" class="absolute left-3 top-2.5 text-slate-400" />
          <input v-model="searchTerm" class="h-9 w-full rounded-md border border-slate-200 bg-transparent pl-9 pr-3 text-sm outline-none focus:border-slate-400 dark:border-slate-700" placeholder="Search pages" aria-label="Search navigation" @focus="searchOpen = true" @keydown.esc="searchOpen = false" />
          <div v-if="searchOpen && searchTerm.trim()" class="absolute right-0 top-11 z-50 w-full overflow-hidden rounded-md border border-slate-200 bg-white shadow-lg dark:border-slate-700 dark:bg-slate-900">
            <button v-for="item in searchResults" :key="item.path" class="flex w-full px-3 py-2 text-left text-sm hover:bg-slate-100 dark:hover:bg-slate-800" @click="goTo(item.path)">{{ item.label }}</button>
            <p v-if="!searchResults.length" class="px-3 py-3 text-sm text-slate-500">No matching pages.</p>
          </div>
        </div>
        <button class="grid h-9 w-9 place-items-center rounded-md border border-slate-200 hover:bg-slate-100 dark:border-slate-700 dark:hover:bg-slate-800" @click="toggleTheme" aria-label="Toggle theme">
          <Moon v-if="preferences.theme !== 'dark'" :size="17" /><Sun v-else :size="17" />
        </button>
        <div class="relative">
        <button class="relative grid h-9 w-9 place-items-center rounded-md border border-slate-200 hover:bg-slate-100 dark:border-slate-700 dark:hover:bg-slate-800" aria-label="Notifications" :aria-expanded="notificationsOpen" @click="notificationsOpen = !notificationsOpen; actionsOpen = false; profileOpen = false">
          <Bell :size="17" />
        </button>
        <section v-if="notificationsOpen" class="absolute right-0 top-11 z-50 w-72 rounded-lg border border-slate-200 bg-white p-4 shadow-lg dark:border-slate-700 dark:bg-slate-900">
          <h2 class="text-sm font-semibold">Notifications</h2>
          <p class="mt-2 text-sm text-slate-500">{{ preferences.notifications ? 'No reminders are configured yet.' : 'Notifications are turned off in settings.' }}</p>
          <RouterLink to="/settings" class="mt-3 inline-block text-sm font-medium underline">Notification settings</RouterLink>
        </section>
        </div>
        <div class="relative hidden sm:block">
          <button class="flex h-9 items-center gap-2 rounded-md bg-slate-900 px-3 text-sm text-white dark:bg-slate-100 dark:text-slate-950" :aria-expanded="actionsOpen" @click="actionsOpen = !actionsOpen; notificationsOpen = false; profileOpen = false">
            <Plus :size="16" /><span>Quick actions</span>
          </button>
          <div v-if="actionsOpen" class="absolute right-0 top-11 z-50 w-48 rounded-lg border border-slate-200 bg-white p-1 shadow-lg dark:border-slate-700 dark:bg-slate-900">
            <RouterLink to="/income?new=1" class="block rounded px-3 py-2 text-sm hover:bg-slate-100 dark:hover:bg-slate-800">Record income</RouterLink>
            <RouterLink to="/expenses?new=1" class="block rounded px-3 py-2 text-sm hover:bg-slate-100 dark:hover:bg-slate-800">Record expense</RouterLink>
            <RouterLink to="/wallets?new=1" class="block rounded px-3 py-2 text-sm hover:bg-slate-100 dark:hover:bg-slate-800">Add account</RouterLink>
          </div>
        </div>
        <div class="relative">
          <button class="grid h-9 w-9 place-items-center rounded-full bg-slate-200 text-xs font-semibold dark:bg-slate-700" :aria-label="`Account menu for ${auth.user?.email ?? 'user'}`" :aria-expanded="profileOpen" @click="profileOpen = !profileOpen; notificationsOpen = false; actionsOpen = false">
            {{ userInitials || 'ML' }}
          </button>
          <div v-if="profileOpen" class="absolute right-0 top-11 z-50 w-56 rounded-lg border border-slate-200 bg-white p-2 shadow-lg dark:border-slate-700 dark:bg-slate-900">
            <p class="truncate px-2 py-2 text-xs text-slate-500">{{ auth.user?.email ?? 'Account' }}</p>
            <RouterLink to="/profile" class="flex items-center gap-2 rounded px-2 py-2 text-sm hover:bg-slate-100 dark:hover:bg-slate-800"><UserRound :size="15" />Profile</RouterLink>
            <button class="flex w-full items-center gap-2 rounded px-2 py-2 text-left text-sm hover:bg-slate-100 disabled:opacity-50 dark:hover:bg-slate-800" :disabled="signingOut" @click="signOut"><LogOut :size="15" />{{ signingOut ? 'Signing out…' : 'Sign out' }}</button>
          </div>
        </div>
      </header>

      <main class="mx-auto max-w-[1500px] p-4 lg:p-6">
        <p v-if="actionError" role="alert" class="mb-4 rounded-md bg-red-50 px-3 py-2 text-sm text-red-700 dark:bg-red-950 dark:text-red-300">{{ actionError }}</p>
        <RouterView />
      </main>
    </div>
  </div>
</template>
