import { defineStore } from 'pinia'
import { supabase } from '../lib/supabase'
import { useAuthStore } from './auth'

type JsonRecord = Record<string, unknown>

export const usePreferencesStore = defineStore('preferences', {
  state: () => ({
    notifications: true,
    moduleNavigation: true,
    theme: 'light' as 'light' | 'dark',
    notificationPreferences: {} as JsonRecord,
    moduleVisibility: {} as JsonRecord,
    privacySettings: {} as JsonRecord,
    loaded: false,
    loading: false,
    saving: false,
    error: '',
    message: '',
  }),
  actions: {
    applyTheme(theme: 'light' | 'dark') {
      this.theme = theme
      document.documentElement.classList.toggle('dark', theme === 'dark')
      localStorage.setItem('mylife-theme', theme)
    },
    async load() {
      if (this.loaded || this.loading) return
      const auth = useAuthStore()
      this.loading = true
      this.error = ''
      try {
        const savedTheme = localStorage.getItem('mylife-theme')
        this.applyTheme(savedTheme === 'dark' ? 'dark' : 'light')
        if (!supabase || !auth.user) {
          this.loaded = true
          return
        }
        const { data, error } = await supabase
          .from('user_settings')
          .select('notification_preferences, module_visibility, privacy_settings')
          .eq('user_id', auth.user.id)
          .maybeSingle()
        if (error) throw error
        this.notificationPreferences = data?.notification_preferences ?? {}
        this.moduleVisibility = data?.module_visibility ?? {}
        this.privacySettings = data?.privacy_settings ?? {}
        this.notifications = this.notificationPreferences.enabled !== false
        this.moduleNavigation = this.moduleVisibility.all !== false
        const preferenceTheme = this.privacySettings.theme
        this.applyTheme(preferenceTheme === 'dark' || preferenceTheme === 'light'
          ? preferenceTheme
          : savedTheme === 'dark' ? 'dark' : 'light')
        this.loaded = true
      } catch (caught) {
        this.error = caught instanceof Error ? caught.message : 'Could not load preferences.'
      } finally {
        this.loading = false
      }
    },
    async save() {
      const auth = useAuthStore()
      this.error = ''
      this.message = ''
      if (!supabase || !auth.user) {
        this.error = 'Sign in with a configured Supabase project to save settings.'
        return false
      }
      this.saving = true
      try {
        const notificationPreferences = {
          ...this.notificationPreferences,
          enabled: this.notifications,
        }
        const moduleVisibility = {
          ...this.moduleVisibility,
          all: this.moduleNavigation,
        }
        const privacySettings = { ...this.privacySettings, theme: this.theme }
        const { error } = await supabase.from('user_settings').upsert({
          user_id: auth.user.id,
          notification_preferences: notificationPreferences,
          module_visibility: moduleVisibility,
          privacy_settings: privacySettings,
        })
        if (error) throw error
        this.notificationPreferences = notificationPreferences
        this.moduleVisibility = moduleVisibility
        this.privacySettings = privacySettings
        this.applyTheme(this.theme)
        this.loaded = true
        this.message = 'Settings saved.'
        return true
      } catch (caught) {
        this.error = caught instanceof Error ? caught.message : 'Could not save settings.'
        return false
      } finally {
        this.saving = false
      }
    },
  },
})
