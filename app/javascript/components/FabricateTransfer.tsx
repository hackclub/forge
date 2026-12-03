import { useState } from 'react'

const FABRICATE_URL = 'https://fabricate.hackclub.com'

export default function FabricateTransfer({
  projectId,
  projectName,
  stage,
  approvedDesign,
}: {
  projectId: number
  projectName: string
  stage: 'build' | 'design'
  approvedDesign: boolean
}) {
  const [open, setOpen] = useState(false)
  const [submitting, setSubmitting] = useState(false)
  const csrfToken =
    typeof document !== 'undefined'
      ? document.querySelector<HTMLMetaElement>('meta[name="csrf-token"]')?.content || ''
      : ''

  return (
    <div className="bg-[#1c1b1b] ghost-border p-6">
      <h4 className="text-xs font-bold uppercase tracking-[0.2em] text-stone-500 font-headline mb-3">
        {stage === 'build' ? 'Ship Your Build on Fabricate' : 'Move to Fabricate'}
      </h4>
      <p className="text-stone-400 text-xs mb-3">
        {stage === 'build'
          ? "Forge can't take this build anymore, but you can bring it to Fabricate and ship it there."
          : "Forge isn't taking design ships anymore, but you can bring this design to Fabricate and ship it there."}
      </p>
      <button
        type="button"
        onClick={() => setOpen(true)}
        className="w-full signature-smolder text-[#4c1a00] font-headline font-bold py-3 uppercase tracking-wider text-xs flex items-center justify-center gap-2 cursor-pointer active:scale-95 transition-transform"
      >
        <span className="material-symbols-outlined text-base">move_up</span>
        Move to Fabricate
      </button>

      {open && (
        <div className="fixed inset-0 bg-black/70 flex items-center justify-center z-50 p-4">
          <div className="bg-[#1c1b1b] ghost-border max-w-lg w-full p-8 space-y-6 max-h-[90vh] overflow-y-auto">
            <div>
              <h3 className="text-2xl font-headline font-bold text-[#e5e2e1] tracking-tight mb-3">
                Move this project to Fabricate?
              </h3>
              <p className="text-stone-400 text-sm leading-relaxed">
                <a href={FABRICATE_URL} target="_blank" rel="noopener noreferrer" className="text-[#ffb595] underline">
                  Fabricate
                </a>{' '}
                is Hack Club&apos;s newest hardware program. Here&apos;s what happens when you move{' '}
                <span className="text-[#e5e2e1] font-bold">{projectName}</span> there:
              </p>
            </div>
            <ul className="space-y-2 text-sm text-stone-400">
              <li>• Its details, cover image and the devlogs you wrote are copied to Fabricate.</li>
              <li>• If you haven&apos;t used Fabricate before, your account there is set up with your Forge name.</li>
              <li>
                • You&apos;ll sign in to Fabricate with Hack Club and land on the project, ready to keep working on it
                there.
              </li>
              {stage === 'build' && (
                <li>
                  •{' '}
                  {approvedDesign
                    ? 'Build time in devlogs you wrote after Forge approved your design'
                    : 'Build time in your devlogs'}{' '}
                  counts toward your ship there: 7 chips per hour, or up to 15 with a poster, logo or video.
                </li>
              )}
              <li className="text-amber-200">
                • It stays on Forge, but it can&apos;t be submitted to Forge for review anymore. This can&apos;t be
                undone.
              </li>
            </ul>
            <p className="text-stone-500 text-xs">
              Want to see how Fabricate works first?{' '}
              <a
                href={`${FABRICATE_URL}/docs/overview`}
                target="_blank"
                rel="noopener noreferrer"
                className="text-[#ffb595] underline"
              >
                Read the overview
              </a>
            </p>
            <form
              action={`/projects/${projectId}/fabricate_transfer`}
              method="post"
              onSubmit={() => setSubmitting(true)}
              className="flex gap-3"
            >
              <input type="hidden" name="authenticity_token" value={csrfToken} />
              <button
                type="submit"
                disabled={submitting}
                className="flex-1 signature-smolder text-[#4c1a00] font-headline font-bold py-3 uppercase tracking-wider text-sm disabled:opacity-40 disabled:cursor-not-allowed cursor-pointer active:scale-95 transition-transform"
              >
                {submitting ? 'Moving…' : 'Move to Fabricate'}
              </button>
              <button
                type="button"
                onClick={() => setOpen(false)}
                className="ghost-border bg-[#0e0e0e] hover:bg-[#2a2a2a] text-stone-400 px-5 py-3 text-sm font-headline font-bold uppercase tracking-wider cursor-pointer transition-colors"
              >
                Cancel
              </button>
            </form>
          </div>
        </div>
      )}
    </div>
  )
}
