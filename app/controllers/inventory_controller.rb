# frozen_string_literal: true

class InventoryController < ApplicationController
  # Optional authentication - only if Devise is present
  # before_action :authenticate_user! if defined?(Devise)

  # GET /inventory/scan
  def scan
    # Render scanner UI
  end

  # POST /inventory/lookup
  def lookup
    sku = params[:sku]
    product = Product.find_by(sku: sku)

    if product
      render json: {
        found: true,
        product: {
          id: product.id,
          name: product.name,
          sku: product.sku,
          stock: product.stock
        }
      }, status: :ok
    else
      render json: { found: false }, status: :not_found
    end
  end

  # GET /inventory/:id
  def show
    product = Product.find(params[:id])
    render json: {
      id: product.id,
      name: product.name,
      sku: product.sku,
      stock: product.stock
    }, status: :ok
  rescue ActiveRecord::RecordNotFound
    render json: { error: "Product not found" }, status: :not_found
  end

  # POST /inventory/:id/adjust
  def adjust
    product = Product.find(params[:id])
    change = params[:change].to_i
    reason = params[:reason] || "manual adjustment"

    product.adjust_stock!(delta: change, user: current_user_if_available, reason: reason)

    # Get the latest audit record
    audit = product.stock_audits.last

    render json: {
      success: true,
      product: {
        id: product.id,
        name: product.name,
        sku: product.sku,
        stock: product.stock
      },
      audit: {
        id: audit.id,
        product_id: audit.product_id,
        change: audit.change,
        quantity_before: audit.quantity_before,
        quantity_after: audit.quantity_after,
        reason: audit.reason,
        created_at: audit.created_at
      }
    }, status: :ok
  rescue ArgumentError => e
    render json: { success: false, error: e.message }, status: :unprocessable_entity
  rescue ActiveRecord::StaleObjectError
    render json: {
      success: false,
      error: "Conflict: inventory changed concurrently. Try again."
    }, status: :conflict
  rescue ActiveRecord::RecordNotFound
    render json: { error: "Product not found" }, status: :not_found
  end

  # POST /inventory/bulk_upload
  def bulk_upload
    unless params[:file]
      render json: { error: "No file provided" }, status: :bad_request
      return
    end

    uploaded_file = params[:file]
    user_id = current_user_if_available&.id

    # Save uploaded file to temp location
    temp_file = Tempfile.new(["bulk_upload", ".csv"])
    temp_file.binmode
    temp_file.write(uploaded_file.read)
    temp_file.rewind
    temp_file.close

    BulkStockCsvJob.perform_later(temp_file.path, user_id)

    render json: { success: true, message: "CSV upload queued for processing" }, status: :accepted
  rescue StandardError => e
    render json: { success: false, error: e.message }, status: :internal_server_error
  end

  private

  def current_user_if_available
    # Support Devise if present, otherwise return nil
    return current_user if defined?(Devise) && respond_to?(:current_user, true)

    nil
  end
end

