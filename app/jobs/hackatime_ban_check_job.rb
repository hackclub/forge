class HackatimeBanCheckJob < ApplicationJob
  queue_as :background

  def perform
    return unless HackatimeService.enabled?

    banned_ids = matching_user_ids(HackatimeService.banned_users)

    User.kept.where.not(hackatime_banned_at: nil).where.not(id: banned_ids).update_all(hackatime_banned_at: nil)
    User.kept.where(id: banned_ids, hackatime_banned_at: nil).update_all(hackatime_banned_at: Time.current)

    User.kept.where(id: banned_ids, is_banned: false).find_each do |user|
      next if unbanned_by_staff?(user)

      UserBan.apply!(user, reason: "Banned on Hackatime", metadata: { reason: "hackatime_auto_ban", hackatime_banned_at: user.hackatime_banned_at })
    rescue StandardError => e
      Rails.logger.error("HackatimeBanCheckJob failed for user #{user.id}: #{e.class}: #{e.message}")
      Sentry.capture_exception(e) if defined?(Sentry)
    end
  end

  private

  def matching_user_ids(hackatime_users)
    slack_ids = hackatime_users.pluck(:slack_id).compact_blank
    hca_ids = hackatime_users.pluck(:hca_id).compact_blank
    emails = hackatime_users.pluck(:email).compact_blank.map(&:downcase)

    User.kept.where(slack_id: slack_ids)
      .or(User.kept.where(hca_id: hca_ids))
      .or(User.kept.where("LOWER(users.email) IN (?)", emails))
      .pluck(:id)
  end

  def unbanned_by_staff?(user)
    AuditEvent.for_action("user.unbanned").for_target("User", user.id).exists?(created_at: user.hackatime_banned_at..)
  end
end
