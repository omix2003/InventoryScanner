# frozen_string_literal: true

require "csv"

class BulkStockCsvJob < ApplicationJob
  queue_as :default

  # Process CSV file for bulk stock updates
  # @param file_path [String] Path to the CSV file
  # @param user_id [Integer, nil] Optional user ID who initiated the upload
  def perform(file_path, user_id = nil)
    user = user_id ? find_user(user_id) : nil
    row_number = 0

    CSV.foreach(file_path, headers: true) do |row|
      row_number += 1
      process_row(row, user, row_number)
    rescue StandardError => e
      Rails.logger.error("Error processing row #{row_number}: #{e.message}")
      Rails.logger.error("Row data: #{row.inspect}")
      # Continue processing next row
    end
  rescue Errno::ENOENT => e
    Rails.logger.error("CSV file not found: #{file_path}")
    Rails.logger.error(e.message)
  rescue CSV::MalformedCSVError => e
    Rails.logger.error("Malformed CSV file: #{e.message}")
  rescue StandardError => e
    Rails.logger.error("Unexpected error processing CSV: #{e.message}")
    Rails.logger.error(e.backtrace.join("\n"))
  end

  private

  def process_row(row, user, row_number)
    sku = row["sku"]&.strip
    change_str = row["change"]&.strip
    reason = row["reason"]&.strip || "bulk upload"

    if sku.blank?
      Rails.logger.warn("Row #{row_number}: SKU is blank, skipping")
      return
    end

    if change_str.blank?
      Rails.logger.warn("Row #{row_number}: Change is blank for SKU #{sku}, skipping")
      return
    end

    change = change_str.to_i
    if change.zero?
      Rails.logger.warn("Row #{row_number}: Change is zero for SKU #{sku}, skipping")
      return
    end

    product = Product.find_by(sku: sku)
    if product.nil?
      Rails.logger.warn("Row #{row_number}: Product with SKU #{sku} not found, skipping")
      return
    end

    product.adjust_stock!(delta: change, user: user, reason: reason)
    Rails.logger.info("Row #{row_number}: Updated SKU #{sku} by #{change}")
  rescue ArgumentError => e
    Rails.logger.warn("Row #{row_number}: Validation error for SKU #{sku}: #{e.message}")
  rescue ActiveRecord::StaleObjectError => e
    Rails.logger.warn("Row #{row_number}: Concurrent modification for SKU #{sku}, retrying...")
    # Retry once
    retry
  rescue StandardError => e
    Rails.logger.error("Row #{row_number}: Unexpected error for SKU #{sku}: #{e.message}")
    raise
  end

  def find_user(user_id)
    # Support Devise User model if present
    if defined?(User) && User.respond_to?(:find_by)
      User.find_by(id: user_id)
    else
      nil
    end
  end
end

