# frozen_string_literal: true

class ProductsController < ApplicationController
  # Optional authentication - only if Devise is present
  # before_action :authenticate_user! if defined?(Devise)

  # POST /products
  def create
    product = Product.new(product_params)

    if product.save
      render json: {
        id: product.id,
        name: product.name,
        sku: product.sku,
        stock: product.stock
      }, status: :created
    else
      render json: {
        errors: product.errors.full_messages
      }, status: :unprocessable_entity
    end
  end

  private

  def product_params
    params.require(:product).permit(:sku, :name, :stock)
  end
end


