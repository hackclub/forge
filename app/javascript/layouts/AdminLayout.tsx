import { useEffect, useState } from 'react'
import type { ReactNode } from 'react'
import { usePage } from '@inertiajs/react'
import { AlertTriangle } from 'lucide-react'
import FlashMessages from '@/components/FlashMessages'
import AdminSidebar from '@/components/admin/AdminSidebar'
import { useAdminDark } from '@/hooks/useAdminDark'
import { cn } from '@/components/admin/lib/cn'

function getInitialCollapsed(): boolean {
  if (typeof window === 'undefined') return false
  const isMobile = window.innerWidth < 640
  try {
    const stored = localStorage.getItem('admin-sidebar-collapsed')
    if (stored !== null) return stored !== '0'
  } catch {}
  return isMobile
}

export default function AdminLayout({ children, flush }: { children: ReactNode; flush?: boolean }) {
  const { nda_bypassed } = usePage<{ nda_bypassed?: boolean }>().props
  const [dark, toggleDark] = useAdminDark()
  const [collapsed, setCollapsed] = useState<boolean>(() => getInitialCollapsed())

  useEffect(() => {
    document.title = 'Forge Admin'
  }, [])

  const toggleCollapsed = () => {
    setCollapsed((prev) => {
      const next = !prev
      try {
        localStorage.setItem('admin-sidebar-collapsed', next ? '1' : '0')
      } catch {}
      return next
    })
  }

  return (
    <div className={cn('admin bg-background text-foreground min-h-screen', dark && 'dark')}>
      <AdminSidebar collapsed={collapsed} onToggle={toggleCollapsed} dark={dark} onToggleDark={toggleDark} />
      <div
        className={cn(
          'pt-10 sm:pt-0 flex flex-col transition-[padding] duration-200 ease-in-out',
          flush ? 'h-dvh' : 'min-h-screen',
          collapsed ? 'sm:pl-12' : 'sm:pl-56',
          'print:!pl-0 print:!pt-0',
        )}
      >
        {nda_bypassed && (
          <div className="flex items-center gap-2 border-b border-amber-500/30 bg-amber-500/10 px-6 py-2 text-sm text-amber-600 dark:text-amber-400">
            <AlertTriangle className="size-4 shrink-0" />
            NDA bypass active — you're accessing Forge Admin without a verified NDA.{' '}
            <a
              href="https://nda.hackclub.com/"
              target="_blank"
              rel="noreferrer"
              className="underline underline-offset-4"
            >
              Sign the NDA
            </a>
          </div>
        )}
        <FlashMessages />
        <main className={flush ? 'flex-1 min-h-0 flex flex-col' : 'flex-1 min-w-0 p-4 sm:p-6'}>{children}</main>
      </div>
    </div>
  )
}
