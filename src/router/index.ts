import { createRouter, createWebHistory } from 'vue-router'
import { useAuthStore } from '../stores/auth'
import { isSupabaseConfigured } from '../lib/supabase'

const router = createRouter({
  history: createWebHistory(),
  routes: [
    { path: '/auth', component: () => import('../views/AuthView.vue'), meta: { guest: true } },
    {
      path: '/',
      component: () => import('../layouts/AppShell.vue'),
      meta: { requiresAuth: true },
      children: [
        { path: '', redirect: '/dashboard' },
        { path: 'dashboard', component: () => import('../views/DashboardView.vue') },
        { path: 'finance', component: () => import('../views/FinanceOverviewView.vue') },
        { path: 'transactions', component: () => import('../views/TransactionsView.vue') },
        { path: 'income', component: () => import('../views/TransactionsView.vue') },
        { path: 'expenses', component: () => import('../views/TransactionsView.vue') },
        { path: 'wallets', component: () => import('../views/AccountsView.vue') },
        { path: 'profile', component: () => import('../views/ProfileView.vue') },
        { path: 'settings', component: () => import('../views/SettingsView.vue') },
        { path: 'security', component: () => import('../views/SecurityView.vue') },
        { path: ':pathMatch(.*)*', component: () => import('../views/ModulePlaceholderView.vue') },
      ],
    },
  ],
})

router.beforeEach(async (to) => {
  const auth = useAuthStore()
  if (!auth.initialized) await auth.initialize()
  if (!isSupabaseConfigured) return true
  if (to.meta.requiresAuth && !auth.isAuthenticated) return '/auth'
  if (to.meta.guest && auth.isAuthenticated) return '/dashboard'
  return true
})

export default router
