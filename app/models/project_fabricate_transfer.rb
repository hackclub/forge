# == Schema Information
#
# Table name: project_fabricate_transfers
#
#  id         :bigint           not null, primary key
#  stage      :string           not null
#  created_at :datetime         not null
#  updated_at :datetime         not null
#  project_id :bigint           not null
#  user_id    :bigint           not null
#
# Indexes
#
#  index_project_fabricate_transfers_on_project_id  (project_id) UNIQUE
#  index_project_fabricate_transfers_on_user_id     (user_id)
#
# Foreign Keys
#
#  fk_rails_...  (project_id => projects.id)
#  fk_rails_...  (user_id => users.id)
#
# Nothing is sent to Fabricate. The owner follows fabricate_url, signs in with
# Hack Club there, and Fabricate pulls the project from our public API,
# importing it only once this record exists and the owner's Slack ID matches.
class ProjectFabricateTransfer < ApplicationRecord
  BASE_URL = ENV.fetch("FABRICATE_BASE_URL", "https://fabricate.hackclub.com").freeze
  OVERVIEW_URL = "#{BASE_URL}/docs/overview".freeze
  STAGES = %w[build design].freeze

  has_paper_trail

  belongs_to :project
  belongs_to :user

  validates :project_id, uniqueness: true
  validates :stage, inclusion: { in: STAGES }

  def self.build_reviews_open?
    FeatureFlag.enabled?("fabricate_build_review_transfers")
  end

  def self.designs_open?
    FeatureFlag.enabled?("fabricate_design_transfers")
  end

  def fabricate_url = "#{BASE_URL}/imports/forge/#{project_id}"

  # Devlog id => seconds Fabricate pays for. A design Forge approved was paid
  # for every devlog up to approval, so only later ones count.
  def payable_build_seconds
    return {} unless stage == "build"

    scope = project.devlogs
    scope = scope.where("devlogs.created_at > ?", project.reviewed_at) unless project.build_review?
    scope.to_h { |devlog| [ devlog.id, (devlog.parsed_hours.to_f * 3600).round ] }
  end
end
