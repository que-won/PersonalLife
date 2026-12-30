import vue from '@vitejs/plugin-vue'
import { defineConfig } from 'vite'
import tailwindcss from '@tailwindcss/vite'
import { VitePWA } from 'vite-plugin-pwa'

// https://vite.dev/config/
export default defineConfig({
  plugins: [
    vue(),
    tailwindcss(),
    VitePWA({
      registerType: 'autoUpdate',
      manifest: {
        name: 'MyLife System',
        short_name: 'MyLife',
        description: 'Every Goal. Every Milestone. Every Chapter.',
        theme_color: '#0f172a',
        background_color: '#f8fafc',
        display: 'standalone',
      },
      workbox: {
        navigateFallbackDenylist: [/^\/_/, /^\/auth/],
      },
    }),
  ],
})
