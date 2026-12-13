import { createElement, Fragment } from 'react'
import { createInertiaApp } from '@inertiajs/react'
import { createRoot } from 'react-dom/client'
import DefaultLayout from '../layouts/DefaultLayout'
import AdminLayout from '../layouts/AdminLayout'
import ImpersonationBanner from '../components/ImpersonationBanner'
import type { ComponentType, ReactNode } from 'react'

interface PageModule {
  default: ComponentType & { layout?: (page: ReactNode) => ReactNode; __wrapped?: boolean }
}

// Enhance server-rendered markdown links (internal prefetch + Inertia visits)
import './markdown-links'

const pages = import.meta.glob<PageModule>('../pages/**/*.tsx')

createInertiaApp({
  resolve: async (name) => {
    const importPage = pages[`../pages/${name}.tsx`]
    if (!importPage) {
      console.error(`Missing Inertia page component: '${name}.tsx'`)
      return undefined as unknown as PageModule['default']
    }

    const page = await importPage()

    if (!page.default.__wrapped) {
      const userLayout = page.default.layout
      const baseLayout =
        userLayout ??
        (name.startsWith('Admin/')
          ? (p: ReactNode) => createElement(AdminLayout, null, p)
          : (p: ReactNode) => createElement(DefaultLayout, null, p))

      page.default.layout = (p: ReactNode) =>
        createElement(Fragment, null, baseLayout(p), createElement(ImpersonationBanner))
      page.default.__wrapped = true
    }
    return page.default
  },

  setup({ el, App, props }) {
    if (el) {
      createRoot(el).render(createElement(App, props))
    }
  },

  defaults: {
    form: {
      forceIndicesArrayFormatInFormData: false,
    },
  },
})
