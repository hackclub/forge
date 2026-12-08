class AddCreatedByToOrders < ActiveRecord::Migration[8.1]
  def change
    add_reference :orders, :created_by, foreign_key: { to_table: :users }
  end
end
