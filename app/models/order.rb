# == Schema Information
#
# Table name: orders
#
#  id                 :bigint           not null, primary key
#  amount_usd         :decimal(10, 2)
#  coin_cost          :decimal(10, 2)   not null
#  description        :text
#  fulfilled_at       :datetime
#  fulfillment_method :string
#  hcb_card_frozen_at :datetime
#  hcb_grant_link     :string
#  kind               :string           not null
#  quantity           :integer          default(1), not null
#  region             :string
#  review_notes       :text
#  reviewed_at        :datetime
#  slack_message_ts   :string
#  status             :integer          default("pending"), not null
#  created_at         :datetime         not null
#  updated_at         :datetime         not null
#  assigned_to_id     :bigint
#  created_by_id      :bigint
#  project_id         :bigint
#  reviewer_id        :bigint
#  shop_item_id       :bigint
#  user_id            :bigint           not null
#
# Indexes
#
#  index_orders_on_assigned_to_id    (assigned_to_id)
#  index_orders_on_created_by_id     (created_by_id)
#  index_orders_on_kind              (kind)
#  index_orders_on_project_id        (project_id)
#  index_orders_on_region            (region)
#  index_orders_on_reviewer_id       (reviewer_id)
#  index_orders_on_shop_item_id      (shop_item_id)
#  index_orders_on_slack_message_ts  (slack_message_ts)
#  index_orders_on_status            (status)
#  index_orders_on_user_id           (user_id)
#
# Foreign Keys
#
#  fk_rails_...  (assigned_to_id => users.id)
#  fk_rails_...  (created_by_id => users.id)
#  fk_rails_...  (project_id => projects.id)
#  fk_rails_...  (reviewer_id => users.id)
#  fk_rails_...  (shop_item_id => shop_items.id)
#  fk_rails_...  (user_id => users.id)
#
class Order < ApplicationRecord
  include HasRegion

  has_paper_trail

  KINDS = %w[direct_grant shop_item supercon_ticket flight_reimbursement referral_pin].freeze
  FULFILLMENT_METHODS = %w[grant physical_product].freeze
  ALLOWED_SCREENSHOT_CONTENT_TYPES = %w[
    image/png
    image/jpeg
    image/gif
    image/webp
    image/bmp
    image/tiff
    image/heic
    image/heif
    image/avif
  ].freeze
  DIRECT_GRANT_RATIO = 1.0
  SUPERCON_TICKET_COST = 300
  FLIGHT_REIMBURSEMENT_COST = 8
  FLIGHT_REIMBURSEMENT_USD = 10
  KIND_LABELS = {
    "direct_grant" => "Direct project grant",
    "supercon_ticket" => "Supercon ticket",
    "flight_reimbursement" => "$#{FLIGHT_REIMBURSEMENT_USD} flight reimbursement",
    "referral_pin" => "Forge referral pin"
  }.freeze

  belongs_to :user
  belongs_to :project, optional: true
  belongs_to :shop_item, optional: true
  belongs_to :reviewer, class_name: "User", optional: true
  belongs_to :assigned_to, class_name: "User", optional: true
  belongs_to :created_by, class_name: "User", optional: true

  has_one_attached :shipping_screenshot
  has_one :referral_pin, dependent: :destroy

  enum :status, { pending: 0, approved: 1, fulfilled: 2, rejected: 3 }

  validates :kind, inclusion: { in: KINDS }
  validates :fulfillment_method, inclusion: { in: FULFILLMENT_METHODS }, allow_nil: true
  validates :coin_cost, numericality: { greater_than: 0 }, unless: -> { referral_pin? || manual? }
  validates :coin_cost, numericality: { greater_than_or_equal_to: 0 }, if: :manual?
  validates :coin_cost, numericality: { equal_to: 0 }, if: :referral_pin?
  validates :quantity, numericality: { only_integer: true, greater_than: 0 }
  validates :amount_usd, numericality: { greater_than: 0 }, if: :direct_grant?
  validates :region, inclusion: { in: REGION_KEYS }, allow_nil: true
  validate :direct_grant_must_have_owned_project
  validate :shop_item_must_be_present

  before_create :assign_fulfillment_user, if: :physical?

  scope :open, -> { where(status: %i[pending approved]) }

  def direct_grant?
    kind == "direct_grant"
  end

  def shop_item?
    kind == "shop_item"
  end

  def supercon_ticket?
    kind == "supercon_ticket"
  end

  def flight_reimbursement?
    kind == "flight_reimbursement"
  end

  def referral_pin?
    kind == "referral_pin"
  end

  def manual?
    created_by_id.present?
  end

  def physical?
    shop_item? || referral_pin?
  end

  def kind_label
    KIND_LABELS[kind] || shop_item&.name || "Shop item"
  end

  def grant_purpose
    direct_grant? ? "Project Funding" : shop_item&.grant_purpose
  end

  def grant_description
    return shop_item&.hcb_description unless direct_grant?

    "please only spend this on parts/hardware for your forge project! (#{project&.name})"
  end

  def grant_amount_usd
    return amount_usd&.to_f unless shop_item?
    return nil if shop_item&.internal_price_usd.blank?

    (shop_item.internal_price_usd.to_f * quantity).round(2)
  end

  def grant_amount_cents
    usd = grant_amount_usd
    usd && (usd * 100).round
  end

  def self.direct_grant_cost(amount_usd)
    (amount_usd.to_f * DIRECT_GRANT_RATIO).round(2)
  end

  private

  def direct_grant_must_have_owned_project
    return unless direct_grant?

    if project_id.blank?
      errors.add(:project_id, "is required for a direct grant")
    elsif project && project.user_id != user_id
      errors.add(:project_id, "must be one of your own projects")
    end
  end

  def shop_item_must_be_present
    return unless shop_item?

    errors.add(:shop_item_id, "is required") if shop_item_id.blank?
  end

  def assign_fulfillment_user
    return if region.blank?

    self.assigned_to = User
      .where("'fulfillment' = ANY(roles)")
      .where("? = ANY(fulfillment_regions)", region)
      .select("users.*, (SELECT COUNT(*) FROM orders WHERE orders.assigned_to_id = users.id AND orders.status IN (0, 1)) AS open_count")
      .order(Arel.sql("open_count ASC"))
      .first
  end
end
