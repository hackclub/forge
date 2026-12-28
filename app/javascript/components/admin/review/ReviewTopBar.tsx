import { useState } from 'react'
import { Link } from '@inertiajs/react'
import {
  ArrowLeft,
  Check,
  Copy,
  ExternalLink,
  Flag,
  GitBranch,
  Keyboard,
  StickyNote,
  User as UserIcon,
} from 'lucide-react'
import { Badge } from '@/components/admin/ui/badge'
import { Button } from '@/components/admin/ui/button'
import { Separator } from '@/components/admin/ui/separator'
import { isSafeUrl, statusBadge } from './helpers'
import type { ReviewProject, ReviewSession } from './types'

export function ReviewTopBar({
  project,
  session,
  nextPendingId,
  queuePath,
  onTrack,
  onShowHelp,
  notesCount,
  onToggleNotes,
  flagged,
  onFlag,
  canFlag,
  commitsUrl,
  demoUrl,
}: {
  project: ReviewProject
  session: ReviewSession | null
  nextPendingId: number | null
  queuePath: string
  onTrack: (button: string, metadata?: Record<string, unknown>) => void
  onShowHelp: () => void
  notesCount: number
  onToggleNotes: () => void
  flagged: boolean
  onFlag: () => void
  canFlag: boolean
  commitsUrl: string | null
  demoUrl: string | null
}) {
  const [copied, setCopied] = useState(false)
  const copyRepo = () => {
    if (!isSafeUrl(project.repo_link)) return
    navigator.clipboard
      ?.writeText(project.repo_link)
      .then(() => {
        setCopied(true)
        window.setTimeout(() => setCopied(false), 1500)
      })
      .catch(() => {})
  }

  return (
    <div className="z-40 bg-gradient-to-b from-card to-card/60 border-b border-border px-3 sm:px-4 py-2 flex items-center gap-2 shrink-0 flex-wrap">
      <Button variant="outline" size="sm" asChild onClick={() => onTrack('end_session')}>
        <Link href={queuePath}>
          <ArrowLeft className="size-4" />
          <span className="hidden sm:inline">End Session</span>
          <span className="sm:hidden">End</span>
        </Link>
      </Button>
      {nextPendingId && (
        <Button variant="ghost" size="sm" asChild onClick={() => onTrack('skip', { next_id: nextPendingId })}>
          <Link href={`/admin/reviews/${nextPendingId}`}>Skip</Link>
        </Button>
      )}

      {session && (
        <span
          className="inline-flex items-center gap-1.5 text-xs text-muted-foreground"
          title="Your review session is active. Time is being recorded — refresh-safe, resumes the same session."
        >
          <span className="relative flex size-2">
            <span className="absolute inline-flex h-full w-full rounded-full bg-emerald-500 opacity-75 animate-ping" />
            <span className="relative inline-flex size-2 rounded-full bg-emerald-500" />
          </span>
          <span className="hidden sm:inline">Session active</span>
        </span>
      )}

      <Separator orientation="vertical" className="max-sm:hidden h-6" />

      <a
        href={`/admin/projects/${project.id}`}
        target="_blank"
        rel="noopener noreferrer"
        className="min-w-0 basis-full sm:basis-auto order-last sm:order-none font-semibold truncate hover:underline"
      >
        {project.name}
      </a>
      <span className="hidden sm:inline text-sm text-muted-foreground">
        by{' '}
        <a
          href={`/admin/users/${project.user_id}`}
          target="_blank"
          rel="noopener noreferrer"
          className="hover:underline text-foreground"
        >
          {project.user_display_name}
        </a>
      </span>
      {statusBadge(project.status)}
      {project.requirements_check && (
        <Badge
          variant="success"
          title={`Requirements checked${project.requirements_check.checked_by ? ` by ${project.requirements_check.checked_by}` : ''} · ${project.requirements_check.checked_at}`}
        >
          <Check className="size-3" />
          Requirements met
        </Badge>
      )}

      <div className="flex items-center gap-1.5 ml-auto max-w-full overflow-x-auto [scrollbar-width:none] [&>*]:shrink-0">
        <Button variant="ghost" size="sm" onClick={onToggleNotes} title="Notes (n)">
          <StickyNote className="size-4" />
          Notes{notesCount > 0 ? ` (${notesCount})` : ''}
        </Button>
        {canFlag && !flagged && (
          <Button variant="ghost" size="sm" onClick={onFlag} title="Flag for review">
            <Flag className="size-4" />
            Flag
          </Button>
        )}
        <Button
          variant="ghost"
          size="icon"
          className="max-lg:hidden"
          onClick={onShowHelp}
          title="Keyboard shortcuts (?)"
          aria-label="Keyboard shortcuts"
        >
          <Keyboard className="size-4" />
        </Button>

        <Separator orientation="vertical" className="max-lg:hidden h-6" />

        <Button variant="outline" size="sm" asChild onClick={() => onTrack('open_user')}>
          <a href={`/admin/users/${project.user_id}`} target="_blank" rel="noopener noreferrer">
            <UserIcon className="size-4" />
            User
          </a>
        </Button>
        {isSafeUrl(project.repo_link) && (
          <>
            <Button
              variant="outline"
              size="sm"
              asChild
              onClick={() => onTrack('open_repo', { url: project.repo_link })}
            >
              <a href={project.repo_link} target="_blank" rel="noopener noreferrer">
                <GitBranch className="size-4" />
                Repo
              </a>
            </Button>
            <Button variant="ghost" size="icon" onClick={copyRepo} title="Copy repo URL" aria-label="Copy repo URL">
              {copied ? <Check className="size-4" /> : <Copy className="size-4" />}
            </Button>
          </>
        )}
        {isSafeUrl(commitsUrl) && (
          <Button variant="outline" size="sm" asChild>
            <a href={commitsUrl} target="_blank" rel="noopener noreferrer">
              <GitBranch className="size-4" />
              Commits
            </a>
          </Button>
        )}
        {isSafeUrl(demoUrl) && (
          <Button variant="outline" size="sm" asChild>
            <a href={demoUrl} target="_blank" rel="noopener noreferrer">
              <ExternalLink className="size-4" />
              Demo
            </a>
          </Button>
        )}
        <Button variant="outline" size="sm" asChild onClick={() => onTrack('open_public')}>
          <a href={`/projects/${project.id}`} target="_blank" rel="noopener noreferrer">
            <ExternalLink className="size-4" />
            Public
          </a>
        </Button>
      </div>
    </div>
  )
}
