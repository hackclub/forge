# == Schema Information
#
# Table name: mcp_tokens
#
#  id           :bigint           not null, primary key
#  last_used_at :datetime
#  name         :string           not null
#  token_digest :string           not null
#  created_at   :datetime         not null
#  updated_at   :datetime         not null
#  user_id      :bigint           not null
#
# Indexes
#
#  index_mcp_tokens_on_token_digest  (token_digest) UNIQUE
#  index_mcp_tokens_on_user_id       (user_id)
#
# Foreign Keys
#
#  fk_rails_...  (user_id => users.id)
#
class McpToken < ApplicationRecord
  PREFIX = "forge_mcp_".freeze

  belongs_to :user

  attr_reader :plaintext

  before_validation :generate_token, on: :create

  validates :name, presence: true, length: { maximum: 60 }
  validates :token_digest, presence: true, uniqueness: true

  def self.authenticate(plaintext)
    return if plaintext.blank?

    includes(:user).find_by(token_digest: digest(plaintext))
  end

  def self.digest(plaintext)
    Digest::SHA256.hexdigest(plaintext)
  end

  def record_use!
    return if last_used_at&.after?(1.minute.ago)

    update_columns(last_used_at: Time.current)
  end

  private

  def generate_token
    @plaintext = "#{PREFIX}#{SecureRandom.base58(40)}"
    self.token_digest = self.class.digest(@plaintext)
  end
end
