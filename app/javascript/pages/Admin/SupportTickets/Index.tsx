import { useEffect, useRef, useState } from 'react'
import type { ReactNode } from 'react'
import { InfiniteScroll, Link, router } from '@inertiajs/react'
import { Archive, ArrowLeft, CheckCircle2, Download, ExternalLink, Search, Send, Trash2, Trophy, UserPlus } from 'lucide-react'
import { Badge } from '@/components/admin/ui/badge'
import { Button } from '@/components/admin/ui/button'
import { Card, CardContent, CardHeader, CardTitle } from '@/components/admin/ui/card'
import { Input } from '@/components/admin/ui/input'
import { cn } from '@/components/admin/lib/cn'
import AdminLayout from '@/layouts/AdminLayout'
import type { AdminSupportTicketRow, SupportLeaderboardEntry, SupportThreadMessage, SupportTicketStatus } from '@/types'

type Filters = { status: string; query: string; sort: string }
type Can = { reply: boolean; claim: boolean; resolve: boolean; destroy: boolean }

const STATUSES = [
  { key: 'open', label: 'Open' },
  { key: 'claimed', label: 'Claimed' },
  { key: 'resolved', label: 'Resolved' },
  { key: 'all', label: 'All' },
]

const TICKET_PROPS = ['ticket', 'messages', 'can', 'flash']

function queryString(filters: Filters) {
  const params = new URLSearchParams()
  if (filters.status !== 'open') params.set('status', filters.status)
  if (filters.query) params.set('query', filters.query)
  if (filters.sort !== 'oldest') params.set('sort', filters.sort)
  const qs = params.toString()
  return qs ? `?${qs}` : ''
}

function statusBadge(status: SupportTicketStatus) {
  switch (status) {
    case 'open':
      return <Badge variant="warning">Open</Badge>
    case 'claimed':
      return <Badge variant="secondary">Claimed</Badge>
    case 'resolved':
      return <Badge variant="success">Resolved</Badge>
  }
}

function Avatar({ name, url, className }: { name: string | null; url: string | null; className: string }) {
  return url ? (
    <img src={url} alt="" className={cn('rounded-full shrink-0', className)} />
  ) : (
    <div
      className={cn(
        'rounded-full bg-muted text-muted-foreground flex items-center justify-center font-medium shrink-0',
        className,
      )}
    >
      {name?.[0] || '?'}
    </div>
  )
}

export default function AdminSupportTicketsIndex({
  tickets,
  filters,
  counts,
  stale_count,
  leaderboard,
  ticket,
  messages,
  can,
}: {
  tickets: AdminSupportTicketRow[]
  filters: Filters
  counts: Record<string, number>
  stale_count: number
  leaderboard?: SupportLeaderboardEntry[]
  ticket: AdminSupportTicketRow | null
  messages: SupportThreadMessage[]
  can: Can | null
}) {
  const [search, setSearch] = useState(filters.query)
  const listRef = useRef<HTMLDivElement>(null)
  const qs = queryString(filters)

  function apply(changes: Partial<Filters>) {
    const next = { ...filters, ...changes }
    router.get(
      `${window.location.pathname}${queryString(next)}`,
      {},
      {
        only: ['tickets', 'filters', 'flash'],
        reset: ['tickets'],
        preserveState: true,
        preserveScroll: true,
        replace: true,
        onSuccess: () => listRef.current?.scrollTo({ top: 0 }),
      },
    )
  }

  useEffect(() => {
    const query = search.trim()
    if (query === filters.query) return
    const timeout = setTimeout(() => apply({ query }), 300)
    return () => clearTimeout(timeout)
  }, [search, filters.query])

  return (
    <div className="flex-1 min-h-0 flex">
      <aside
        className={cn('w-full md:w-80 shrink-0 border-r border-border flex-col', ticket ? 'hidden md:flex' : 'flex')}
      >
        <div className="p-4 space-y-3 border-b border-border">
          <div className="flex items-center justify-between gap-2">
            <Link
              href={`/admin/support${qs}`}
              only={[...TICKET_PROPS, 'leaderboard']}
              preserveState
              className="block text-lg font-semibold tracking-tight"
            >
              Support
            </Link>
            <Button asChild variant="outline" size="sm">
              <a href="/admin/support/export">
                <Download className="size-4" />
                Export CSV
              </a>
            </Button>
          </div>
          <div className="relative">
            <Search className="size-4 absolute left-3 top-1/2 -translate-y-1/2 text-muted-foreground pointer-events-none" />
            <Input
              type="search"
              value={search}
              onChange={(e) => setSearch(e.target.value)}
              placeholder="Search author or message…"
              className="pl-9"
            />
          </div>
          <div className="flex gap-2 flex-wrap">
            {STATUSES.map((s) => (
              <button
                key={s.key}
                onClick={() => apply({ status: s.key })}
                className={cn(
                  'px-3 py-1.5 text-xs font-medium rounded-md border transition-colors cursor-pointer',
                  filters.status === s.key
                    ? 'bg-primary text-primary-foreground border-primary'
                    : 'border-border bg-background text-muted-foreground hover:bg-accent hover:text-foreground',
                )}
              >
                {s.label}
              </button>
            ))}
          </div>
          <select
            aria-label="Sort"
            value={filters.sort}
            onChange={(e) => apply({ sort: e.target.value })}
            className="flex h-9 w-full rounded-md border border-input bg-background px-3 py-1 text-sm text-foreground focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring"
          >
            <option value="oldest">Oldest first</option>
            <option value="newest">Newest first</option>
          </select>
        </div>

        <div ref={listRef} className="flex-1 overflow-y-auto">
          <InfiniteScroll
            data="tickets"
            preserveUrl
            loading={() => <p className="text-xs text-muted-foreground text-center py-3">Loading…</p>}
          >
            {tickets.length === 0 && (
              <p className="text-sm text-muted-foreground py-10 text-center">No tickets found.</p>
            )}
            {tickets.map((row) => {
              const current = ticket?.id === row.id ? ticket : row
              return (
                <Link
                  key={row.id}
                  href={`/admin/support/${row.id}${qs}`}
                  only={TICKET_PROPS}
                  preserveState
                  className={cn(
                    'flex gap-3 px-4 py-3 border-b border-border transition-colors hover:bg-accent',
                    ticket?.id === row.id && 'bg-accent',
                  )}
                >
                  <Avatar name={row.slack_display_name} url={row.slack_avatar_url} className="size-8 text-sm" />
                  <div className="min-w-0 flex-1">
                    <div className="flex items-center gap-2">
                      <p className="text-sm font-medium truncate flex-1">{row.slack_display_name}</p>
                      <span className="text-xs text-muted-foreground whitespace-nowrap">{row.created_at}</span>
                    </div>
                    <p className="text-xs text-muted-foreground truncate mt-0.5">{row.original_text}</p>
                    <div className="flex items-center gap-2 mt-1.5">
                      {statusBadge(current.status)}
                      <span className="text-xs text-muted-foreground truncate">
                        {current.claimed_by_name || current.resolved_by_name || ''}
                      </span>
                    </div>
                  </div>
                </Link>
              )
            })}
          </InfiniteScroll>
        </div>
      </aside>

      <section className={cn('flex-1 min-w-0 overflow-y-auto p-6', !ticket && 'hidden md:block')} scroll-region="">
        {ticket && can ? (
          <TicketPane key={ticket.id} ticket={ticket} messages={messages} can={can} qs={qs} />
        ) : (
          <Overview counts={counts} staleCount={stale_count} leaderboard={leaderboard ?? []} qs={qs} />
        )}
      </section>
    </div>
  )
}

AdminSupportTicketsIndex.layout = (page: ReactNode) => <AdminLayout flush>{page}</AdminLayout>

function Overview({
  counts,
  staleCount,
  leaderboard,
  qs,
}: {
  counts: Record<string, number>
  staleCount: number
  leaderboard: SupportLeaderboardEntry[]
  qs: string
}) {
  const [closing, setClosing] = useState(false)
  const staleLabel = `${staleCount} stale ticket${staleCount === 1 ? '' : 's'}`

  function closeStale() {
    if (!confirm(`Close ${staleLabel} over a month old? This posts a message as you in each Slack thread.`)) return
    router.post(
      `/admin/support/close_stale${qs}`,
      {},
      { onStart: () => setClosing(true), onFinish: () => setClosing(false) },
    )
  }

  return (
    <div className="max-w-4xl mx-auto space-y-6">
      <div className="flex items-center justify-between gap-2">
        <h1 className="text-2xl font-semibold tracking-tight">Support Tickets</h1>
        {staleCount > 0 && (
          <Button variant="outline" size="sm" disabled={closing} onClick={closeStale}>
            <Archive className="size-4" />
            Close {staleLabel}
          </Button>
        )}
      </div>

      <div className="grid grid-cols-2 md:grid-cols-4 gap-3">
        {[
          { label: 'Total', value: counts.all },
          { label: 'Open', value: counts.open },
          { label: 'Claimed', value: counts.claimed },
          { label: 'Resolved', value: counts.resolved },
        ].map((stat) => (
          <Card key={stat.label}>
            <CardContent className="p-4">
              <span className="text-xs text-muted-foreground uppercase tracking-wide">{stat.label}</span>
              <p className="text-2xl font-semibold mt-1">{stat.value ?? 0}</p>
            </CardContent>
          </Card>
        ))}
      </div>

      <Card>
        <CardHeader>
          <CardTitle className="flex items-center gap-2">
            <Trophy className="size-4" />
            Leaderboard
          </CardTitle>
        </CardHeader>
        <CardContent>
          {leaderboard.length === 0 ? (
            <p className="text-sm text-muted-foreground">No resolved tickets yet.</p>
          ) : (
            <div className="space-y-2">
              {leaderboard.map((entry, i) => (
                <div key={entry.name} className="flex items-center justify-between">
                  <div className="flex items-center gap-3">
                    <span
                      className={cn(
                        'text-sm font-semibold',
                        i === 0 && 'text-amber-600 dark:text-amber-400',
                        i === 1 && 'text-foreground',
                        i === 2 && 'text-orange-600 dark:text-orange-400',
                        i > 2 && 'text-muted-foreground',
                      )}
                    >
                      #{i + 1}
                    </span>
                    <span className="text-sm">{entry.name}</span>
                  </div>
                  <span className="text-sm font-medium">{entry.count}</span>
                </div>
              ))}
            </div>
          )}
        </CardContent>
      </Card>
    </div>
  )
}

function TicketPane({
  ticket,
  messages,
  can,
  qs,
}: {
  ticket: AdminSupportTicketRow
  messages: SupportThreadMessage[]
  can: Can
  qs: string
}) {
  const [replyText, setReplyText] = useState('')
  const [sending, setSending] = useState(false)
  const actionOptions = { only: [...TICKET_PROPS, 'counts'], preserveState: true, preserveScroll: true }

  function handleReply(e: React.FormEvent) {
    e.preventDefault()
    if (!replyText.trim() || sending) return
    setSending(true)
    router.post(
      `/admin/support/${ticket.id}/reply${qs}`,
      { message: replyText },
      {
        ...actionOptions,
        onFinish: () => {
          setReplyText('')
          setSending(false)
        },
      },
    )
  }

  return (
    <div className="max-w-4xl mx-auto space-y-4">
      <Button variant="ghost" size="sm" asChild className="md:hidden">
        <Link href={`/admin/support${qs}`} only={[...TICKET_PROPS, 'leaderboard']} preserveState>
          <ArrowLeft className="size-4" />
          Back to tickets
        </Link>
      </Button>

      <div className="flex items-start gap-4">
        <Avatar name={ticket.slack_display_name} url={ticket.slack_avatar_url} className="size-12" />
        <div className="flex-1 min-w-0">
          <div className="flex items-center gap-2 flex-wrap">
            <h1 className="text-2xl font-semibold tracking-tight">{ticket.slack_display_name}</h1>
            {statusBadge(ticket.status)}
          </div>
          <p className="text-xs text-muted-foreground mt-1">{ticket.created_at}</p>
          {ticket.claimed_by_name && (
            <p className="text-xs text-muted-foreground">Claimed by {ticket.claimed_by_name}</p>
          )}
          {ticket.resolved_by_name && (
            <p className="text-xs text-muted-foreground">
              Resolved by {ticket.resolved_by_name}
              {ticket.resolved_at ? ` at ${ticket.resolved_at}` : ''}
            </p>
          )}
        </div>
      </div>

      <div className="flex gap-2 flex-wrap">
        {ticket.slack_thread_url && (
          <Button asChild variant="outline" size="sm">
            <a href={ticket.slack_thread_url} target="_blank" rel="noopener noreferrer">
              <ExternalLink className="size-4" />
              View in Slack
            </a>
          </Button>
        )}
        {ticket.bts_thread_url && (
          <Button asChild variant="outline" size="sm">
            <a href={ticket.bts_thread_url} target="_blank" rel="noopener noreferrer">
              <ExternalLink className="size-4" />
              BTS thread
            </a>
          </Button>
        )}
        {can.claim && ticket.status === 'open' && (
          <Button
            variant="outline"
            size="sm"
            onClick={() => router.post(`/admin/support/${ticket.id}/claim${qs}`, {}, actionOptions)}
          >
            <UserPlus className="size-4" />
            Claim
          </Button>
        )}
        {can.resolve && ticket.status !== 'resolved' && (
          <Button
            size="sm"
            onClick={() => {
              if (confirm('Mark this ticket as resolved?'))
                router.post(`/admin/support/${ticket.id}/resolve${qs}`, {}, actionOptions)
            }}
          >
            <CheckCircle2 className="size-4" />
            Resolve
          </Button>
        )}
        {can.destroy && (
          <Button
            variant="destructive"
            size="sm"
            onClick={() => {
              if (confirm('Permanently delete this ticket?')) router.delete(`/admin/support/${ticket.id}${qs}`)
            }}
          >
            <Trash2 className="size-4" />
            Delete
          </Button>
        )}
      </div>

      <div className="space-y-2">
        {messages.length === 0 ? (
          <Card>
            <CardContent className="p-6 text-sm text-muted-foreground text-center">No messages yet.</CardContent>
          </Card>
        ) : (
          messages.map((msg) => (
            <Card key={msg.ts}>
              <CardContent className="p-3 flex gap-3">
                <Avatar name={msg.display_name} url={msg.avatar_url} className="size-8 text-xs" />
                <div className="flex-1 min-w-0">
                  <div className="flex items-center gap-2">
                    <span className="text-sm font-medium">{msg.display_name}</span>
                    <span className="text-xs text-muted-foreground">{msg.created_at}</span>
                  </div>
                  <p className="text-sm whitespace-pre-wrap break-words mt-1">{msg.text}</p>
                </div>
              </CardContent>
            </Card>
          ))
        )}
      </div>

      {can.reply && (
        <form onSubmit={handleReply} className="flex gap-2">
          <Input
            type="text"
            value={replyText}
            onChange={(e) => setReplyText(e.target.value)}
            placeholder="Type a reply…"
            className="flex-1"
          />
          <Button type="submit" disabled={sending || !replyText.trim()}>
            <Send className="size-4" />
            Send
          </Button>
        </form>
      )}
    </div>
  )
}
