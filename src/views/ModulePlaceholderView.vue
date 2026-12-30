<script setup lang="ts">
import { useRoute } from 'vue-router'
const route = useRoute()
</script>

<template>
  <section class="grid min-h-[420px] place-items-center rounded-lg border border-dashed border-slate-300 bg-white text-center dark:border-slate-700 dark:bg-slate-900">
    <div>
      <p class="text-sm font-medium text-slate-500">Module foundation ready</p>
      <h2 class="mt-2 text-xl font-semibold">{{ String(route.params.pathMatch ?? 'Module') }}</h2>
      <p class="mt-2 max-w-md text-sm text-slate-400">This module is scheduled in the implementation roadmap and will preserve all records as one integrated system.</p>
    </div>
  </section>
</template>
