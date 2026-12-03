class AddFabricateTransferFeatureFlags < ActiveRecord::Migration[8.1]
  def up
    execute <<-SQL.squish
      INSERT INTO feature_flags (name, enabled, description, created_at, updated_at)
      VALUES
        ('fabricate_design_transfers', false, 'Let owners move designs Forge never approved or funded to Fabricate', NOW(), NOW()),
        ('fabricate_build_review_transfers', false, 'Let owners move draft and returned build reviews to Fabricate', NOW(), NOW())
      ON CONFLICT (name) DO NOTHING
    SQL
  end

  def down
    execute <<-SQL.squish
      DELETE FROM feature_flags
      WHERE name IN ('fabricate_design_transfers', 'fabricate_build_review_transfers')
    SQL
  end
end
