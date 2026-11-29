import { useState } from 'react'
import { Link, router, useForm, usePage } from '@inertiajs/react'
import { ArrowLeft, Search, X } from 'lucide-react'
import { Button } from '@/components/admin/ui/button'
import { Card, CardContent, CardHeader, CardTitle } from '@/components/admin/ui/card'
import { Input } from '@/components/admin/ui/input'
import { Textarea } from '@/components/admin/ui/textarea'
import { tierCoinRate } from '@/lib/tiers'
import type { ProjectTier, SharedProps } from '@/types'

interface Owner {
  id: number
  display_name: string
  email: string
  avatar: string
}

interface OwnerProject {
  id: number
  name: string
  tier: ProjectTier
  can_parent: boolean
  can_link: boolean
}

const TIERS: { value: ProjectTier; label: string }[] = [
  { value: 'tier_4', label: `Tier 4 - ${tierCoinRate('tier_4')}` },
  { value: 'tier_3', label: `Tier 3 - ${tierCoinRate('tier_3')}` },
  { value: 'tier_2', label: `Tier 2 - ${tierCoinRate('tier_2')}` },
  { value: 'tier_1', label: `Tier 1 - ${tierCoinRate('tier_1')}` },
  { value: 'tier_build_review', label: `Build Review - ${tierCoinRate('tier_build_review')}` },
]

const selectClass =
  'w-full h-9 rounded-md border border-border bg-background px-3 text-sm text-foreground cursor-pointer'

function Field({ label, hint, children }: { label: string; hint?: string; children: React.ReactNode }) {
  return (
    <div className="space-y-1.5">
      <label className="text-xs font-medium text-muted-foreground">{label}</label>
      {children}
      {hint && <p className="text-xs text-muted-foreground">{hint}</p>}
    </div>
  )
}

export default function AdminProjectsNew({
  owner,
  owner_projects,
  user_results,
  query,
}: {
  owner: Owner | null
  owner_projects: OwnerProject[]
  user_results: Owner[]
  query: string
}) {
  const { errors } = usePage<SharedProps>().props
  const [searchQuery, setSearchQuery] = useState(query)
  const [tagsInput, setTagsInput] = useState('')

  const form = useForm({
    user_id: owner?.id ?? '',
    name: '',
    subtitle: '',
    description: '',
    pitch_text: '',
    repo_link: '',
    tier: 'tier_4' as ProjectTier,
    status: '',
    parent_project_id: '',
    linked_project_id: '',
    uses_ai: false,
    ai_usage: '',
    tags: [] as string[],
  })

  const isBuildReview = form.data.tier === 'tier_build_review'
  const isAdvanced = form.data.tier === 'tier_1'
  const parentOptions = owner_projects.filter((p) => p.can_parent)
  const linkOptions = owner_projects.filter((p) => p.can_link)

  function searchUsers(e: React.FormEvent) {
    e.preventDefault()
    router.get('/admin/projects/new', { query: searchQuery }, { preserveState: true })
  }

  function setTier(tier: ProjectTier) {
    form.setData((data) => ({
      ...data,
      tier,
      status: '',
      parent_project_id: tier === 'tier_build_review' ? '' : data.parent_project_id,
      linked_project_id: tier === 'tier_build_review' ? data.linked_project_id : '',
    }))
  }

  function submit(e: React.FormEvent) {
    e.preventDefault()
    form.transform((data) => ({
      project: {
        ...data,
        tags: tagsInput
          .split(',')
          .map((t) => t.trim())
          .filter(Boolean),
      },
    }))
    form.post('/admin/projects')
  }

  return (
    <div className="max-w-3xl mx-auto space-y-6">
      <div>
        <Link
          href="/admin/projects"
          className="text-xs text-muted-foreground hover:text-foreground inline-flex items-center gap-1 mb-2"
        >
          <ArrowLeft className="size-3" />
          All Projects
        </Link>
        <h1 className="text-2xl font-semibold tracking-tight">New Project</h1>
        <p className="text-sm text-muted-foreground mt-1">Create a project on behalf of a user.</p>
      </div>

      <Card>
        <CardHeader>
          <CardTitle>Owner</CardTitle>
        </CardHeader>
        <CardContent className="space-y-3">
          {owner ? (
            <div className="flex items-center justify-between gap-3">
              <div className="flex items-center gap-3 min-w-0">
                <img src={owner.avatar} alt="" className="size-8 rounded-full" />
                <div className="min-w-0">
                  <p className="text-sm font-medium truncate">{owner.display_name}</p>
                  <p className="text-xs text-muted-foreground truncate">{owner.email}</p>
                </div>
              </div>
              <Button variant="outline" size="sm" asChild>
                <Link href="/admin/projects/new">
                  <X className="size-4" />
                  Change
                </Link>
              </Button>
            </div>
          ) : (
            <>
              <form onSubmit={searchUsers} className="flex gap-2">
                <div className="relative flex-1">
                  <Search className="size-4 absolute left-3 top-1/2 -translate-y-1/2 text-muted-foreground pointer-events-none" />
                  <Input
                    type="search"
                    value={searchQuery}
                    onChange={(e) => setSearchQuery(e.target.value)}
                    placeholder="Name, email, or Slack ID"
                    className="pl-9"
                  />
                </div>
                <Button type="submit" variant="outline">
                  Search
                </Button>
              </form>
              {query && user_results.length === 0 && <p className="text-sm text-muted-foreground">No users found.</p>}
              {user_results.length > 0 && (
                <div className="divide-y divide-border rounded-md border border-border">
                  {user_results.map((u) => (
                    <Link
                      key={u.id}
                      href={`/admin/projects/new?user_id=${u.id}`}
                      className="flex items-center gap-3 px-3 py-2 hover:bg-accent transition-colors"
                    >
                      <img src={u.avatar} alt="" className="size-7 rounded-full" />
                      <div className="min-w-0">
                        <p className="text-sm font-medium truncate">{u.display_name}</p>
                        <p className="text-xs text-muted-foreground truncate">{u.email}</p>
                      </div>
                    </Link>
                  ))}
                </div>
              )}
            </>
          )}
        </CardContent>
      </Card>

      {owner && (
        <form onSubmit={submit}>
          <Card>
            <CardHeader>
              <CardTitle>Details</CardTitle>
            </CardHeader>
            <CardContent className="space-y-4">
              {Object.keys(errors).length > 0 && (
                <ul className="rounded-md border border-destructive/40 bg-destructive/10 p-3 text-sm text-destructive space-y-1">
                  {Object.entries(errors).map(([field, messages]) =>
                    messages.map((msg) => (
                      <li key={`${field}-${msg}`}>
                        {field} {msg}
                      </li>
                    )),
                  )}
                </ul>
              )}

              <div className="grid grid-cols-1 sm:grid-cols-2 gap-4">
                <Field label="Tier">
                  <select
                    value={form.data.tier}
                    onChange={(e) => setTier(e.target.value as ProjectTier)}
                    className={selectClass}
                  >
                    {TIERS.map((t) => (
                      <option key={t.value} value={t.value}>
                        {t.label}
                      </option>
                    ))}
                  </select>
                </Field>
                <Field
                  label="Status"
                  hint={
                    isAdvanced
                      ? 'Pitch Pending puts it in the pitch review queue. Pitch Approved skips pitch review.'
                      : undefined
                  }
                >
                  <select
                    value={form.data.status}
                    onChange={(e) => form.setData('status', e.target.value)}
                    className={selectClass}
                    disabled={!isAdvanced}
                  >
                    {isAdvanced ? (
                      <>
                        <option value="pitch_pending">Pitch Pending</option>
                        <option value="pitch_approved">Pitch Approved</option>
                      </>
                    ) : (
                      <option value="draft">Draft</option>
                    )}
                  </select>
                </Field>
              </div>

              <Field label="Name">
                <Input value={form.data.name} onChange={(e) => form.setData('name', e.target.value)} required />
              </Field>
              <Field label="Short description">
                <Input value={form.data.subtitle} onChange={(e) => form.setData('subtitle', e.target.value)} />
              </Field>
              <Field label="Repository link">
                <Input
                  type="url"
                  value={form.data.repo_link}
                  onChange={(e) => form.setData('repo_link', e.target.value)}
                  placeholder="https://github.com/..."
                />
              </Field>

              {isAdvanced && (
                <Field label="Pitch">
                  <Textarea
                    value={form.data.pitch_text}
                    onChange={(e) => form.setData('pitch_text', e.target.value)}
                    rows={8}
                    placeholder="What they're building, inspo, past projects, why it's worth more than $200, rough BOM..."
                  />
                </Field>
              )}

              <Field label="Admin summary" hint="Only visible to staff.">
                <Textarea
                  value={form.data.description}
                  onChange={(e) => form.setData('description', e.target.value)}
                  rows={3}
                />
              </Field>

              <Field label="Tags" hint="Comma separated.">
                <Input value={tagsInput} onChange={(e) => setTagsInput(e.target.value)} placeholder="pcb, keyboard" />
              </Field>

              {isBuildReview ? (
                <Field label="Linked project" hint="Approved projects that don't have a build review yet.">
                  <select
                    value={form.data.linked_project_id}
                    onChange={(e) => form.setData('linked_project_id', e.target.value)}
                    className={selectClass}
                  >
                    <option value="">None</option>
                    {linkOptions.map((p) => (
                      <option key={p.id} value={p.id}>
                        #{p.id} {p.name}
                      </option>
                    ))}
                  </select>
                </Field>
              ) : (
                <Field
                  label="Parent project"
                  hint="Makes this a subproject. Its tier can't be higher than the parent's."
                >
                  <select
                    value={form.data.parent_project_id}
                    onChange={(e) => form.setData('parent_project_id', e.target.value)}
                    className={selectClass}
                  >
                    <option value="">None</option>
                    {parentOptions.map((p) => (
                      <option key={p.id} value={p.id}>
                        #{p.id} {p.name} ({p.tier.replace('_', ' ')})
                      </option>
                    ))}
                  </select>
                </Field>
              )}

              <label className="flex items-center gap-2 text-sm cursor-pointer">
                <input
                  type="checkbox"
                  checked={form.data.uses_ai}
                  onChange={(e) => form.setData('uses_ai', e.target.checked)}
                />
                Uses AI
              </label>
              {form.data.uses_ai && (
                <Field label="AI usage">
                  <Textarea
                    value={form.data.ai_usage}
                    onChange={(e) => form.setData('ai_usage', e.target.value)}
                    rows={3}
                  />
                </Field>
              )}

              <div className="flex gap-2 pt-2">
                <Button type="submit" disabled={form.processing}>
                  Create Project
                </Button>
                <Button type="button" variant="outline" asChild>
                  <Link href="/admin/projects">Cancel</Link>
                </Button>
              </div>
            </CardContent>
          </Card>
        </form>
      )}
    </div>
  )
}
