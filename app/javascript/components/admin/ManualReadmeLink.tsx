import { useState } from 'react'
import { Link2 } from 'lucide-react'
import { Button } from '@/components/admin/ui/button'
import { Input } from '@/components/admin/ui/input'

export default function ManualReadmeLink({ busy, onSubmit }: { busy: boolean; onSubmit: (url: string) => void }) {
  const [open, setOpen] = useState(false)
  const [url, setUrl] = useState('')

  if (!open) {
    return (
      <Button variant="outline" size="sm" onClick={() => setOpen(true)}>
        <Link2 className="size-3.5" />
        Add raw README link
      </Button>
    )
  }

  return (
    <form
      className="flex w-full max-w-xl items-center gap-2 mx-auto"
      onSubmit={(e) => {
        e.preventDefault()
        if (url.trim()) onSubmit(url.trim())
      }}
    >
      <Input
        type="url"
        value={url}
        onChange={(e) => setUrl(e.target.value)}
        placeholder="https://raw.githubusercontent.com/owner/repo/main/README.md"
        autoFocus
      />
      <Button type="submit" size="sm" disabled={busy || !url.trim()}>
        {busy ? 'Syncing…' : 'Sync'}
      </Button>
      <Button type="button" variant="outline" size="sm" onClick={() => setOpen(false)}>
        Cancel
      </Button>
    </form>
  )
}
