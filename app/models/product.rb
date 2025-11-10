# frozen_string_literal: true

class Product < ApplicationRecord
  validates :sku, presence: true, uniqueness: true
  validates :stock, numericality: { greater_than_or_equal_to: 0 }
  validates :name, presence: true

  has_many :stock_audits, dependent: :destroy

  # Adjusts stock with optimistic locking protection
  # @param delta [Integer] The change in stock (positive for increase, negative for decrease)
  # @param user [User, nil] Optional user who made the change
  # @param reason [String] Reason for the change (default: "manual adjustment")
  # @raise [ArgumentError] if resulting stock would be negative
  # @raise [ActiveRecord::StaleObjectError] if product was modified concurrently
  def adjust_stock!(delta:, user: nil, reason: "manual adjustment")
    with_lock do
      quantity_before = stock
      quantity_after = quantity_before + delta

      if quantity_after < 0
        raise ArgumentError, "Stock cannot be negative. Current: #{quantity_before}, Change: #{delta}"
      end

      self.stock = quantity_after
      save!

      StockAudit.create!(
        product: self,
        change: delta,
        quantity_before: quantity_before,
        quantity_after: quantity_after,
        reason: reason,
        user: user
      )
    end
  end
end

