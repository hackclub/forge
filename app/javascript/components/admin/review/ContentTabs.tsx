import { Fragment, useState } from 'react'
import Markdown from 'react-markdown'
import rehypeRaw from 'rehype-raw'
import rehypeSanitize from 'rehype-sanitize'
import remarkGfm from 'remark-gfm'
import { ArrowUpDown, Check, ChevronRight, ChevronsDownUp, ChevronsUpDown, Clock, Copy, RefreshCw } from 'lucide-react'
import { Badge } from '@/components/admin/ui/badge'
import { Button } from '@/components/admin/ui/button'
import { Tabs, TabsContent, TabsList, TabsTrigger } from '@/components/admin/ui/tabs'
import { JournalDigestPanel } from './JournalDigestPanel'
import { CollapsibleSection } from './CollapsibleSection'
import { cn } from '@/components/admin/lib/cn'
import AdminReviewTimeline, { type ReviewEvent } from '@/components/admin/AdminReviewTimeline'
import { AiCheckPanel } from './AiCheckPanel'
import { RepoTree } from './RepoTree'
import { ChangesSinceReview } from './ChangesSinceReview'
import { NotesPanel } from './NotesPanel'
import ManualReadmeLink from '@/components/admin/ManualReadmeLink'
import type { AiCheckResult, ReviewNote, ReviewProject } from './types'

function CopyJournalButton({ url, label }: { url: string; label: string }) {
  const [copied, setCopied] = useState(false)
  return (
    <Button
      variant="outline"
      size="sm"
      onClick={() => {
        navigator.clipboard
          ?.writeText(url)
          .then(() => {
            setCopied(true)
            window.setTimeout(() => setCopied(false), 1500)
          })
          .catch(() => {})
      }}
    >
      {copied ? <Check className="size-3.5" /> : <Copy className="size-3.5" />}
      {copied ? 'Copied' : label}
    </Button>
  )
}

function CopyDevlogLink({ url }: { url: string }) {
  const [copied, setCopied] = useState(false)
  return (
    <button
      type="button"
      onClick={() => {
        navigator.clipboard
          ?.writeText(url)
          .then(() => {
            setCopied(true)
            window.setTimeout(() => setCopied(false), 1500)
          })
          .catch(() => {})
      }}
      className="ml-auto flex items-center gap-1 text-muted-foreground hover:text-foreground cursor-pointer"
      title="Copy link to this entry"
    >
      {copied ? <Check className="size-3" /> : <Copy className="size-3" />}
      {copied ? 'Copied' : 'Copy link'}
    </button>
  )
}

/**
 * Tabs visible for a project, in the order the number-key shortcuts index them.
 *
 * Pitch and Description only apply to tier 1, where the advanced pitch flow
 * fills them in. Exported so the shortcut handler and the tab strip stay in
 * agreement — otherwise pressing "4" jumps to a tab that renders nothing.
 */
export function visibleTabValues(project: { review_tier: string }): string[] {
  const tabs = ['digest', 'journal', 'readme']
  if (project.review_tier === 'tier_1') tabs.push('pitch', 'description')
  return [...tabs, 'notes', 'timeline', 'ai_check', 'files', 'changes']
}

export function ContentTabs({
  project,
  notes,
  reviewHistory,
  readmeRefreshing,
  onRefreshReadme,
  aiResult,
  aiRanAt,
  aiChecking,
  onRunAiCheck,
  value,
  onValueChange,
  currentUserId,
  isSuperadmin,
}: {
  project: ReviewProject
  notes: ReviewNote[]
  reviewHistory: ReviewEvent[]
  readmeRefreshing: boolean
  onRefreshReadme: (readmeUrl?: string) => void
  aiResult: AiCheckResult | null
  aiRanAt: string | null
  aiChecking: boolean
  onRunAiCheck: () => void
  value: string
  onValueChange: (v: string) => void
  currentUserId: number
  isSuperadmin: boolean
}) {
  const origin = typeof window !== 'undefined' ? window.location.origin : 'https://forge.hackclub.com'
  const isGitJournal = project.devlog_mode === 'git'
  const journalUrl = isGitJournal ? (project.git_journal_url ?? project.repo_link ?? null) : null
  const [journalNewestFirst, setJournalNewestFirst] = useState(false)
  // Long journals are the top complaint from reviewers, so entries start
  // collapsed and open one at a time. The metadata line is never hidden.
  const [openEntries, setOpenEntries] = useState<Set<number>>(new Set())
  const toggleEntry = (id: number) =>
    setOpenEntries((current) => {
      const next = new Set(current)
      if (next.has(id)) next.delete(id)
      else next.add(id)
      return next
    })
  const allOpen = project.devlogs.length > 0 && openEntries.size === project.devlogs.length
  const orderedDevlogs = journalNewestFirst ? [...project.devlogs].reverse() : project.devlogs
  const tierOne = project.review_tier === 'tier_1'

  return (
    <Tabs value={value} onValueChange={onValueChange} className="w-full">
      <TabsList>
        {/* Value stays "digest": it keys off the journal_digest payload. */}
        <TabsTrigger value="digest">Overview</TabsTrigger>
        <TabsTrigger value="journal">Journal ({project.devlogs.length})</TabsTrigger>
        <TabsTrigger value="readme">README</TabsTrigger>
        {tierOne && <TabsTrigger value="pitch">Pitch</TabsTrigger>}
        {tierOne && <TabsTrigger value="description">Description</TabsTrigger>}
        <TabsTrigger value="notes">Notes ({notes.length})</TabsTrigger>
        <TabsTrigger value="timeline">Timeline</TabsTrigger>
        <TabsTrigger value="ai_check">AI Check</TabsTrigger>
        <TabsTrigger value="files">Files</TabsTrigger>
        <TabsTrigger value="changes">Changes</TabsTrigger>
      </TabsList>

      <TabsContent value="digest">
        <JournalDigestPanel digest={project.journal_digest} projectId={project.id} />
      </TabsContent>

      <TabsContent value="journal">
        <div className="mb-2 flex items-center gap-2">
          <Button variant="outline" size="sm" onClick={() => setJournalNewestFirst((v) => !v)}>
            <ArrowUpDown className="size-3.5" />
            {journalNewestFirst ? 'Newest first' : 'Oldest first'}
          </Button>
          <Button
            variant="outline"
            size="sm"
            onClick={() => setOpenEntries(allOpen ? new Set() : new Set(project.devlogs.map((d) => d.id)))}
          >
            {allOpen ? <ChevronsDownUp className="size-3.5" /> : <ChevronsUpDown className="size-3.5" />}
            {allOpen ? 'Collapse all' : 'Expand all'}
          </Button>
          {journalUrl && <CopyJournalButton url={journalUrl} label="Copy JOURNAL.md link" />}
        </div>
        {project.devlogs.length === 0 ? (
          <p className="text-sm text-muted-foreground p-3">No devlog entries yet.</p>
        ) : (
          <div className="space-y-2">
            {orderedDevlogs.map((entry) => (
              <div
                key={entry.id}
                className="rounded-md border border-border bg-card p-3 space-y-2 hover:bg-muted/20 transition-colors"
              >
                <div className="flex items-center gap-2 text-xs flex-wrap">
                  <button
                    type="button"
                    onClick={() => toggleEntry(entry.id)}
                    aria-expanded={openEntries.has(entry.id)}
                    className="flex min-w-0 items-center gap-1.5 text-left cursor-pointer"
                  >
                    <ChevronRight
                      className={cn(
                        'size-3.5 shrink-0 text-muted-foreground transition-transform',
                        openEntries.has(entry.id) && 'rotate-90',
                      )}
                    />
                    <span className="font-semibold text-sm text-foreground">{entry.title}</span>
                  </button>
                  {project.is_group_project && (
                    <span className="flex items-center gap-1 text-muted-foreground">
                      <img src={entry.user_avatar} alt="" className="size-3.5 rounded-full" />
                      {entry.user_display_name}
                    </span>
                  )}
                  <span className="text-muted-foreground">·</span>
                  <span className="text-muted-foreground">{entry.created_at}</span>
                  {entry.time_spent && (
                    <>
                      <span className="text-muted-foreground">·</span>
                      <span className="flex items-center gap-1 text-muted-foreground">
                        <Clock className="size-3" />
                        {entry.time_spent}
                        {entry.time_hours != null && (
                          <span className="font-mono">({entry.time_hours.toFixed(1)}h)</span>
                        )}
                      </span>
                    </>
                  )}
                  {entry.lapse_urls.map((url, i) => (
                    <Fragment key={url}>
                      <span className="text-muted-foreground">·</span>
                      <a
                        href={url}
                        target="_blank"
                        rel="noopener noreferrer"
                        className="flex items-center gap-1 text-foreground hover:underline"
                      >
                        Lapse{entry.lapse_urls.length > 1 ? ` ${i + 1}` : ''} ↗
                      </a>
                    </Fragment>
                  ))}
                  {entry.content_lost && <Badge variant="destructive">Content vanished</Badge>}
                  {!entry.content_lost && !entry.meets_requirements && (
                    <Badge variant="warning">Below requirements</Badge>
                  )}
                  {!isGitJournal && <CopyDevlogLink url={`${origin}/projects/${project.id}/devlogs/${entry.id}`} />}
                </div>
                {openEntries.has(entry.id) ? (
                  <div className="markdown-content text-sm">
                    <Markdown remarkPlugins={[remarkGfm]} rehypePlugins={[rehypeRaw, rehypeSanitize]}>
                      {entry.content}
                    </Markdown>
                  </div>
                ) : (
                  <button
                    type="button"
                    onClick={() => toggleEntry(entry.id)}
                    className="block w-full truncate text-left text-xs text-muted-foreground hover:text-foreground cursor-pointer"
                  >
                    {entry.content
                      .replace(/[#*`>\-_[\]()!]/g, ' ')
                      .replace(/\s+/g, ' ')
                      .trim()
                      .slice(0, 140) || 'Empty entry'}
                    …
                  </button>
                )}
              </div>
            ))}
          </div>
        )}
      </TabsContent>

      <TabsContent value="readme">
        {project.readme_cache ? (
          <div className="rounded-md border border-border bg-card p-3">
            <div className="flex items-center justify-between mb-2">
              <p className="text-xs text-muted-foreground">Fetched {project.readme_fetched_at || '—'}</p>
              <Button variant="outline" size="sm" disabled={readmeRefreshing} onClick={() => onRefreshReadme()}>
                <RefreshCw className={cn('size-3.5', readmeRefreshing && 'animate-spin')} />
                {readmeRefreshing ? 'Fetching…' : 'Refresh'}
              </Button>
            </div>
            <div className="markdown-content text-sm">
              <Markdown remarkPlugins={[remarkGfm]} rehypePlugins={[rehypeRaw, rehypeSanitize]}>
                {project.readme_cache}
              </Markdown>
            </div>
          </div>
        ) : (
          <div className="rounded-md border border-border bg-card p-6 text-center space-y-3">
            <p className="text-sm text-muted-foreground">
              {project.repo_link
                ? 'No README cached yet — pull it now, or paste the raw README link if the fetch fails.'
                : 'No repository linked — paste the raw README link to sync it.'}
            </p>
            {project.repo_link && (
              <Button onClick={() => onRefreshReadme()} disabled={readmeRefreshing}>
                <RefreshCw className={cn('size-4', readmeRefreshing && 'animate-spin')} />
                {readmeRefreshing ? 'Fetching…' : 'Cache README'}
              </Button>
            )}
            <div className="flex justify-center">
              <ManualReadmeLink busy={readmeRefreshing} onSubmit={onRefreshReadme} />
            </div>
          </div>
        )}
      </TabsContent>

      {tierOne && (
        <TabsContent value="pitch">
          {project.pitch_text ? (
            <div className="rounded-md border border-border bg-card p-3 markdown-content text-sm">
              <Markdown remarkPlugins={[remarkGfm]} rehypePlugins={[rehypeRaw, rehypeSanitize]}>
                {project.pitch_text}
              </Markdown>
            </div>
          ) : (
            <p className="text-sm text-muted-foreground p-3">No pitch text on this project.</p>
          )}
        </TabsContent>
      )}

      {tierOne && (
        <TabsContent value="description">
          {project.description ? (
            <div className="rounded-md border border-border bg-card p-3 text-sm whitespace-pre-wrap">
              {project.description}
            </div>
          ) : (
            <p className="text-sm text-muted-foreground p-3">No description.</p>
          )}
        </TabsContent>
      )}

      <TabsContent value="notes">
        <NotesPanel notes={notes} projectId={project.id} currentUserId={currentUserId} isSuperadmin={isSuperadmin} />
      </TabsContent>

      <TabsContent value="timeline">
        {reviewHistory.length === 0 ? (
          <p className="text-sm text-muted-foreground p-3">No timeline events yet.</p>
        ) : (
          <AdminReviewTimeline events={reviewHistory} defaultExpanded />
        )}
      </TabsContent>

      <TabsContent value="ai_check">
        <AiCheckPanel result={aiResult} ranAt={aiRanAt} running={aiChecking} onRun={onRunAiCheck} />
      </TabsContent>

      <TabsContent value="files">
        <RepoTree projectId={project.id} hasRepo={!!project.repo_link} />
      </TabsContent>

      <TabsContent value="changes">
        <ChangesSinceReview projectId={project.id} />
      </TabsContent>
    </Tabs>
  )
}
