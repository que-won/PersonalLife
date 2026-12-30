<script setup lang="ts">
import { onMounted, ref } from 'vue'
import { CircleDollarSign, Wallet, TrendingUp, Target, Trophy, CheckSquare } from '@lucide/vue'

const loading = ref(true)
onMounted(() => setTimeout(() => { loading.value = false }, 350))

const kpis = [
  { label: 'Net worth', value: '$0.00', icon: CircleDollarSign },
  { label: 'Available balance', value: '$0.00', icon: Wallet },
  { label: 'Monthly savings', value: '$0.00', icon: TrendingUp },
  { label: 'Active goals', value: '0', icon: Target },
  { label: 'Achievements', value: '0', icon: Trophy },
  { label: 'Pending tasks', value: '0', icon: CheckSquare },
]
</script>

<template>
  <div class="space-y-6">
    <div class="flex items-end justify-between">
      <div>
        <p class="text-sm text-slate-500">Today</p>
        <h2 class="mt-1 text-2xl font-semibold">Your life at a glance</h2>
      </div>
      <select class="h-9 rounded-md border border-slate-200 bg-white px-3 text-sm dark:border-slate-700 dark:bg-slate-900" aria-label="Dashboard date range">
        <option>This month</option><option>This year</option><option>Custom range</option>
      </select>
    </div>

    <div class="grid gap-3 sm:grid-cols-2 xl:grid-cols-3">
      <article v-for="kpi in kpis" :key="kpi.label" class="rounded-lg border border-slate-200 bg-white p-4 dark:border-slate-800 dark:bg-slate-900">
        <div v-if="loading" class="h-20 animate-pulse rounded bg-slate-100 dark:bg-slate-800"></div>
        <template v-else>
          <div class="flex items-center justify-between">
            <p class="text-sm text-slate-500">{{ kpi.label }}</p>
            <component :is="kpi.icon" :size="18" class="text-slate-400" />
          </div>
          <p class="mt-3 text-2xl font-semibold">{{ kpi.value }}</p>
        </template>
      </article>
    </div>

    <div class="grid gap-4 xl:grid-cols-2">
      <article class="rounded-lg border border-slate-200 bg-white p-5 dark:border-slate-800 dark:bg-slate-900">
        <h3 class="font-semibold">Income vs. expenses</h3>
        <div class="mt-5 grid h-52 place-items-center rounded-md border border-dashed border-slate-200 text-sm text-slate-400 dark:border-slate-700">
          Financial records will appear here
        </div>
      </article>
      <article class="rounded-lg border border-slate-200 bg-white p-5 dark:border-slate-800 dark:bg-slate-900">
        <h3 class="font-semibold">Recent activity</h3>
        <div class="mt-5 grid h-52 place-items-center rounded-md border border-dashed border-slate-200 text-sm text-slate-400 dark:border-slate-700">
          No activity yet
        </div>
      </article>
    </div>
  </div>
</template>
