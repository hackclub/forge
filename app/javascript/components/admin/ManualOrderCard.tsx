import { useForm } from '@inertiajs/react'
import { Button } from '@/components/admin/ui/button'
import { Card, CardContent, CardHeader, CardTitle } from '@/components/admin/ui/card'
import { Input } from '@/components/admin/ui/input'
import { Textarea } from '@/components/admin/ui/textarea'

const selectClass =
  'w-full h-9 rounded-md border border-border bg-background px-3 text-sm text-foreground cursor-pointer'

const KINDS = [
  { value: 'shop_item', label: 'Shop item' },
  { value: 'direct_grant', label: 'Direct project grant' },
  { value: 'supercon_ticket', label: 'Supercon ticket' },
  { value: 'flight_reimbursement', label: 'Flight reimbursement' },
]

export default function ManualOrderCard({
  userId,
  projects,
  shopItems,
}: {
  userId: number
  projects: { id: number; name: string }[]
  shopItems: { id: number; name: string }[]
}) {
  const form = useForm({
    user_id: userId,
    kind: 'shop_item',
    shop_item_id: '',
    project_id: '',
    quantity: '1',
    amount_usd: '',
    coin_cost: '0',
    description: '',
  })
  const kind = form.data.kind

  function submit() {
    if (!confirm('Create this order? It will enter the pending queue.')) return
    form.post('/admin/orders')
  }

  return (
    <Card>
      <CardHeader>
        <CardTitle>Create Order</CardTitle>
      </CardHeader>
      <CardContent className="space-y-3">
        <p className="text-sm text-muted-foreground">
          Place an order on this user's behalf. It starts pending and goes through normal review. Coin cost is deducted
          from their balance; use 0 for free.
        </p>

        <div className="grid grid-cols-1 md:grid-cols-2 gap-2">
          <select value={kind} onChange={(e) => form.setData('kind', e.target.value)} className={selectClass}>
            {KINDS.map((k) => (
              <option key={k.value} value={k.value}>
                {k.label}
              </option>
            ))}
          </select>

          {kind === 'shop_item' && (
            <select
              value={form.data.shop_item_id}
              onChange={(e) => form.setData('shop_item_id', e.target.value)}
              className={selectClass}
            >
              <option value="">Select item…</option>
              {shopItems.map((i) => (
                <option key={i.id} value={i.id}>
                  {i.name}
                </option>
              ))}
            </select>
          )}

          {kind === 'direct_grant' && (
            <select
              value={form.data.project_id}
              onChange={(e) => form.setData('project_id', e.target.value)}
              className={selectClass}
            >
              <option value="">Select project…</option>
              {projects.map((p) => (
                <option key={p.id} value={p.id}>
                  {p.name}
                </option>
              ))}
            </select>
          )}
        </div>

        <div className="grid grid-cols-1 md:grid-cols-3 gap-2">
          {(kind === 'shop_item' || kind === 'flight_reimbursement') && (
            <Input
              type="number"
              min="1"
              value={form.data.quantity}
              onChange={(e) => form.setData('quantity', e.target.value)}
              placeholder="Quantity"
            />
          )}
          {kind === 'direct_grant' && (
            <Input
              type="number"
              step="0.01"
              min="0"
              value={form.data.amount_usd}
              onChange={(e) => form.setData('amount_usd', e.target.value)}
              placeholder="Amount (USD)"
            />
          )}
          <Input
            type="number"
            step="0.01"
            min="0"
            value={form.data.coin_cost}
            onChange={(e) => form.setData('coin_cost', e.target.value)}
            placeholder="Coin cost"
          />
        </div>

        <Textarea
          value={form.data.description}
          onChange={(e) => form.setData('description', e.target.value)}
          placeholder="Description (optional)"
          rows={2}
        />

        <Button onClick={submit} disabled={form.processing} size="sm">
          Create Order
        </Button>
      </CardContent>
    </Card>
  )
}
