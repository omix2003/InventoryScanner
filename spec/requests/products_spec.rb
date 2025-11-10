# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Products API", type: :request do
  describe "POST /products" do
    context "with valid parameters" do
      it "creates a product" do
        post "/products", params: {
          product: {
            name: "New Product",
            sku: "NEW-001",
            stock: 0
          }
        }, as: :json

        expect(response).to have_http_status(:created)
        json = JSON.parse(response.body)
        expect(json["name"]).to eq("New Product")
        expect(json["sku"]).to eq("NEW-001")
        expect(json["stock"]).to eq(0)
        expect(json["id"]).to be_present
      end
    end

    context "with invalid parameters" do
      it "returns 422 with errors" do
        post "/products", params: {
          product: {
            name: "",
            sku: "",
            stock: -1
          }
        }, as: :json

        expect(response).to have_http_status(:unprocessable_entity)
        json = JSON.parse(response.body)
        expect(json["errors"]).to be_present
      end
    end
  end
end


