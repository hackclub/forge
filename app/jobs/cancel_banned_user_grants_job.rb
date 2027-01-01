class CancelBannedUserGrantsJob < ApplicationJob
  queue_as :default
  retry_on HcbService::Error, wait: :polynomially_longer, attempts: 8

  def perform(user_id)
    user = User.find_by(id: user_id)
    return unless user&.is_banned?

    orders = user.orders.where.not(hcb_grant_link: [ nil, "" ])
    failures = orders.group_by { |order| HcbService.grant_public_id(order.hcb_grant_link) }.filter_map do |grant_id, grant_orders|
      if grant_id.blank?
        Rails.logger.error("CancelBannedUserGrantsJob can't parse grant links for orders #{grant_orders.map(&:id).join(', ')}")
        next
      end

      cancel_grant(user, grant_id, grant_orders)
      nil
    rescue HcbService::Error, Faraday::Error => e
      "#{grant_id}: #{e.message}"
    end

    raise HcbService::Error, "Couldn't cancel grants for user #{user.id} (#{failures.join('; ')})" if failures.any?
  end

  private

  def cancel_grant(user, grant_id, grant_orders)
    grant = HcbService.fetch_card_grant(grant_id)
    return unless grant[:status] == "active"

    HcbService.cancel_card_grant!(grant_id)
    AuditEvent.create!(
      action: "user.grant_cancelled",
      target: user,
      target_label: user.display_name,
      metadata: { hcb_card_grant_id: grant_id, order_ids: grant_orders.map(&:id), balance_cents: grant[:balance_cents] }
    )
  end
end
