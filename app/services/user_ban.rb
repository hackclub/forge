module UserBan
  module_function

  def apply!(user, reason:, actor: nil, metadata: {})
    user.update!(is_banned: true, ban_reason: reason)
    AuditEvent.create!(
      actor: actor,
      action: "user.banned",
      target: user,
      target_label: user.display_name,
      metadata: metadata.merge(ban_reason: reason)
    )
    RevokeBannedUserAssetsJob.perform_later(user.id)
  end
end
