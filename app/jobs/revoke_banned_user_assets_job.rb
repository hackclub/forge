class RevokeBannedUserAssetsJob < ApplicationJob
  queue_as :default

  def perform(user_id)
    user = User.find_by(id: user_id)
    return unless user&.is_banned?

    rejected_order_ids = []
    user.with_lock do
      rejected_order_ids = reject_open_orders(user)
      remove_coins(user)
    end

    rejected_order_ids.each { |order_id| FulfillmentNotifyJob.perform_later(order_id) }
    CancelBannedUserGrantsJob.perform_later(user.id)
  end

  private

  def reject_open_orders(user)
    user.orders.open.lock.map do |order|
      order.update!(status: :rejected, reviewed_at: Time.current, review_notes: "User banned: #{user.ban_reason}")
      audit!("order.rejected", target: order, label: order.kind_label, metadata: { reason: "user_banned", coin_cost: order.coin_cost.to_f })
      order.id
    end
  end

  def remove_coins(user)
    balance = user.coin_balance
    return unless balance.positive?

    reason = "Balance removed on ban: #{user.ban_reason}"
    user.coin_adjustments.create!(amount: -balance, reason: reason)
    audit!("user.coins_adjusted", target: user, label: user.display_name, metadata: { amount: -balance, reason: reason, new_balance: user.coin_balance })
  end

  def audit!(action, target:, label:, metadata:)
    AuditEvent.create!(action: action, target: target, target_label: label, metadata: metadata)
  end
end
