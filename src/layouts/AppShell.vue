<script setup lang="ts">
import { computed, ref } from 'vue'
import { RouterLink, RouterView, useRoute } from 'vue-router'
import {
  LayoutDashboard, Route, CalendarDays, Bell, Landmark, ReceiptText, WalletCards,
  PiggyBank, Scale, HandCoins, TrendingUp, Target, Trophy, GraduationCap,
  BriefcaseBusiness, CheckSquare, HeartPulse, NotebookPen, Users, Settings, Shield,
  Menu, Search, Moon, Sun, ChevronLeft, ChevronRight, Plus,
} from '@lucide/vue'

const route = useRoute()
const collapsed = ref(false)
const mobileOpen = ref(false)
const dark = ref(document.documentElement.classList.contains('dark'))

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
    { label: 'Wallets & Accounts', path: '/wallets', icon: WalletCards },
    { label: 'Budgets', path: '/budgets', icon: Scale },
    { label: 'Savings', path: '/savings', icon: PiggyBank },
    { label: 'Debts & Receivables', path: '/debts', icon: HandCoins },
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

function toggleTheme() {
  dark.value = !dark.value
  document.documentElement.classList.toggle('dark', dark.value)
  localStorage.setItem('mylife-theme', dark.value ? 'dark' : 'light')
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
        <button class="hidden rounded-md p-1.5 hover:bg-slate-100 dark:hover:bg-slate-800 lg:block" @click="collapsed = !collapsed" :aria-label="collapsed ? 'Expand sidebar' : 'Collapse sidebar'">
          <ChevronRight v-if="collapsed" :size="18" />
          <ChevronLeft v-else :size="18" />
        </button>
      </div>

      <nav class="flex-1 overflow-y-auto px-3 pb-4">
        <div v-for="group in groups" :key="group.title" class="mt-3">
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

    <div :class="collapsed ? 'lg:pl-[72px]' : 'lg:pl-[248px]'">
      <header class="sticky top-0 z-30 flex h-16 items-center gap-3 border-b border-slate-200 bg-white/95 px-4 backdrop-blur dark:border-slate-800 dark:bg-slate-900/95 lg:px-6">
        <button class="rounded-md p-2 hover:bg-slate-100 dark:hover:bg-slate-800 lg:hidden" @click="mobileOpen = !mobileOpen" aria-label="Open navigation">
          <Menu :size="20" />
        </button>
        <div>
          <p class="text-xs text-slate-400">MyLife /</p>
          <h1 class="text-sm font-semibold">{{ pageTitle }}</h1>
        </div>
        <button class="ml-auto hidden h-9 w-full max-w-[280px] items-center gap-2 rounded-md border border-slate-200 px-3 text-sm text-slate-400 hover:border-slate-300 md:flex dark:border-slate-700">
          <Search :size="16" /><span>Search your life</span>
        </button>
        <button class="grid h-9 w-9 place-items-center rounded-md border border-slate-200 hover:bg-slate-100 dark:border-slate-700 dark:hover:bg-slate-800" @click="toggleTheme" aria-label="Toggle theme">
          <Moon v-if="!dark" :size="17" /><Sun v-else :size="17" />
        </button>
        <button class="relative grid h-9 w-9 place-items-center rounded-md border border-slate-200 hover:bg-slate-100 dark:border-slate-700 dark:hover:bg-slate-800" aria-label="Notifications">
          <Bell :size="17" />
        </button>
        <button class="hidden h-9 items-center gap-2 rounded-md bg-slate-900 px-3 text-sm text-white sm:flex dark:bg-slate-100 dark:text-slate-950">
          <Plus :size="16" /><span>Quick add</span>
        </button>
      </header>

      <main class="mx-auto max-w-[1500px] p-4 lg:p-6">
        <RouterView />
      </main>
    </div>
  </div>
</template>
