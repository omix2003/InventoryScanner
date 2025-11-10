# frozen_string_literal: true

class CreateStockAudits < ActiveRecord::Migration[7.0]
  def change
    create_table :stock_audits do |t|
      t.references :product, null: false, foreign_key: true
      t.integer :change, null: false
      t.integer :quantity_before, null: false
      t.integer :quantity_after, null: false
      t.string :reason, null: false, default: ""
      t.integer :user_id, null: true

      t.timestamps
    end

    add_index :stock_audits, :created_at
    # Note: user_id is an integer reference without foreign key constraint
    # to support optional user association (e.g., if Devise is added later)
  end
end

