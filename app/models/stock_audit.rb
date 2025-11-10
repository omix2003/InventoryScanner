# frozen_string_literal: true

class StockAudit < ApplicationRecord
  belongs_to :product

  # Optional user association (only if User model exists, e.g., with Devise)
  if defined?(User)
    belongs_to :user, optional: true
  end

  validates :change, presence: true
  validates :quantity_before, presence: true
  validates :quantity_after, presence: true
  validates :reason, presence: true
end

