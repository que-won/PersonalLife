import { defineStore } from 'pinia'
import type { User } from '@supabase/supabase-js'
import { supabase } from '../lib/supabase'

export const useAuthStore = defineStore('auth', {
  state: () => ({
    user: null as User | null,
    initialized: false,
    loading: false,
  }),
  getters: {
    isAuthenticated: (state) => Boolean(state.user),
  },
  actions: {
    async initialize() {
      if (!supabase) {
        this.initialized = true
        return
      }
      const { data } = await supabase.auth.getSession()
      this.user = data.session?.user ?? null
      supabase.auth.onAuthStateChange((_event, session) => {
        this.user = session?.user ?? null
      })
      this.initialized = true
    },
    async signIn(email: string, password: string) {
      if (!supabase) throw new Error('Supabase is not configured.')
      this.loading = true
      try {
        const { error } = await supabase.auth.signInWithPassword({ email, password })
        if (error) throw error
      } finally {
        this.loading = false
      }
    },
    async signUp(email: string, password: string, displayName: string) {
      if (!supabase) throw new Error('Supabase is not configured.')
      this.loading = true
      try {
        const { data, error } = await supabase.auth.signUp({
          email,
          password,
          options: { data: { display_name: displayName } },
        })
        if (error) throw error
        this.user = data.session?.user ?? null
        return Boolean(data.session)
      } finally {
        this.loading = false
      }
    },
    async signOut(scope: 'global' | 'local' | 'others' = 'local') {
      if (supabase) {
        const { error } = await supabase.auth.signOut({ scope })
        if (error) throw error
      }
      this.user = null
    },
  },
})
