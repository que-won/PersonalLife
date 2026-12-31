import { createApp } from 'vue'
import { createPinia } from 'pinia'
import router from './router'
import './style.css'
import App from './App.vue'

document.documentElement.classList.toggle('dark', localStorage.getItem('mylife-theme') === 'dark')

createApp(App).use(createPinia()).use(router).mount('#app')
