class Admin::ApplicationController < ApplicationController
  include NdaGate
  include AdminImpersonationGuard

  before_action :require_staff!
  before_action :require_nda!

  inertia_share admin_stats: -> { admin_stats_payload }
  inertia_share admin_permissions: -> { admin_permissions_payload }
  inertia_share nda_bypassed: -> { current_user&.nda_bypass? && !nda_signed? }

  private

  def require_staff!
    raise ActionController::RoutingError, "Not Found" unless current_user&.staff?
  end

  def require_nda!
    return if nda_cleared?

    render inertia: "Admin/NdaGate", props: { nda_url: "https://nda.hackclub.com/" }
  end

  def require_admin!
    raise ActionController::RoutingError, "Not Found" unless current_user&.admin?
  end

  def require_permission!(perm)
    raise ActionController::RoutingError, "Not Found" unless current_user&.has_permission?(perm)
  end

  def admin_stats_payload
    return {} unless nda_cleared?

    Rails.cache.fetch("admin/sidebar_stats", expires_in: 1.minute) do
      tier_counts = Project.kept.where(status: :pending).group(Arel.sql(Project::REVIEW_TIER_SQL)).count
      {
        pending_ships: Ship.where(status: :pending).count,
        pending_pitches: Project.kept.where(status: :pitch_pending).count,
        pending_project_reviews: Project.kept.where(status: :pending).count,
        pending_reviews_tier_1: tier_counts["tier_1"].to_i,
        pending_reviews_tier_2: tier_counts["tier_2"].to_i,
        pending_reviews_tier_3: tier_counts["tier_3"].to_i,
        pending_reviews_tier_4: tier_counts["tier_4"].to_i,
        pending_requirements_checks: Project.kept.where(status: :pending).requirements_unchecked.count,
        flagged_projects: Project.kept.flagged_for_review.count,
        spork_queue: SporkCheck.queued.count,
        projects: Project.kept.count,
        users: User.kept.count,
        pending_orders: Order.pending.count,
        feature_flags: FeatureFlag.count
      }
    end
  end

  def admin_permissions_payload
    user = current_user
    return {} unless user

    {
      is_admin: user.admin?,
      is_superadmin: user.superadmin?,
      pending_reviews: user.has_permission?("pending_reviews"),
      review_tier_1: user.has_permission?("pending_reviews") && user.has_permission?("review_tier_1"),
      review_tier_2: user.has_permission?("pending_reviews") && user.has_permission?("review_tier_2"),
      review_tier_3: user.has_permission?("pending_reviews") && user.has_permission?("review_tier_3"),
      review_tier_4: user.has_permission?("pending_reviews") && user.has_permission?("review_tier_4"),
      review_requirements: user.has_permission?("review_requirements"),
      fraud: user.has_permission?("fraud"),
      projects: user.has_permission?("projects"),
      users: user.has_permission?("users"),
      ships: user.has_permission?("ships"),
      feature_flags: user.has_permission?("feature_flags"),
      audit_log: user.has_permission?("audit_log"),
      metrics: user.has_permission?("metrics"),
      jobs: user.has_permission?("jobs"),
      third_party: user.has_permission?("third_party"),
      support: user.has_permission?("support"),
      orders: user.has_permission?("orders"),
      grant_merges: user.has_permission?("grant_merges") || user.has_permission?("orders"),
      referrals: user.has_permission?("referrals"),
      nda: user.has_permission?("nda"),
      contractor: user.has_permission?("contractor")
    }
  end
end
