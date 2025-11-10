# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Inventory API", type: :request do
  describe "POST /inventory/lookup" do
    let(:product) { create(:product, sku: "TEST-001", name: "Test Product", stock: 5) }

    context "when product exists" do
      it "returns product information" do
        post "/inventory/lookup", params: { sku: "TEST-001" }, as: :json

        expect(response).to have_http_status(:ok)
        json = JSON.parse(response.body)
        expect(json["found"]).to be true
        expect(json["product"]["id"]).to eq(product.id)
        expect(json["product"]["sku"]).to eq("TEST-001")
        expect(json["product"]["name"]).to eq("Test Product")
        expect(json["product"]["stock"]).to eq(5)
      end
    end

    context "when product does not exist" do
      it "returns 404 with found: false" do
        post "/inventory/lookup", params: { sku: "UNKNOWN-001" }, as: :json

        expect(response).to have_http_status(:not_found)
        json = JSON.parse(response.body)
        expect(json["found"]).to be false
      end
    end
  end

  describe "GET /inventory/:id" do
    let(:product) { create(:product, sku: "TEST-002", name: "Test Product 2", stock: 10) }

    it "returns product information" do
      get "/inventory/#{product.id}", as: :json

      expect(response).to have_http_status(:ok)
      json = JSON.parse(response.body)
      expect(json["id"]).to eq(product.id)
      expect(json["sku"]).to eq("TEST-002")
      expect(json["name"]).to eq("Test Product 2")
      expect(json["stock"]).to eq(10)
    end

    context "when product does not exist" do
      it "returns 404" do
        get "/inventory/99999", as: :json

        expect(response).to have_http_status(:not_found)
        json = JSON.parse(response.body)
        expect(json["error"]).to eq("Product not found")
      end
    end
  end

  describe "POST /inventory/:id/adjust" do
    let(:product) { create(:product, stock: 10) }

    context "with valid adjustment" do
      it "decreases stock successfully" do
        post "/inventory/#{product.id}/adjust", params: { change: -1, reason: "picked" }, as: :json

        expect(response).to have_http_status(:ok)
        json = JSON.parse(response.body)
        expect(json["success"]).to be true
        expect(json["product"]["stock"]).to eq(9)
        expect(json["audit"]["change"]).to eq(-1)
        expect(json["audit"]["quantity_before"]).to eq(10)
        expect(json["audit"]["quantity_after"]).to eq(9)
        expect(json["audit"]["reason"]).to eq("picked")
      end

      it "increases stock successfully" do
        post "/inventory/#{product.id}/adjust", params: { change: 5, reason: "restock" }, as: :json

        expect(response).to have_http_status(:ok)
        json = JSON.parse(response.body)
        expect(json["success"]).to be true
        expect(json["product"]["stock"]).to eq(15)
      end
    end

    context "when stock would become negative" do
      it "returns 422 with error message" do
        post "/inventory/#{product.id}/adjust", params: { change: -15, reason: "picked" }, as: :json

        expect(response).to have_http_status(:unprocessable_entity)
        json = JSON.parse(response.body)
        expect(json["success"]).to be false
        expect(json["error"]).to include("Stock cannot be negative")
      end
    end

    context "with concurrent modification" do
      it "returns 409 Conflict" do
        product1 = Product.find(product.id)
        product2 = Product.find(product.id)

        # Simulate concurrent modification
        product1.adjust_stock!(delta: 5)

        post "/inventory/#{product2.id}/adjust", params: { change: 3, reason: "test" }, as: :json

        expect(response).to have_http_status(:conflict)
        json = JSON.parse(response.body)
        expect(json["success"]).to be false
        expect(json["error"]).to include("Conflict: inventory changed concurrently")
      end
    end

    context "when product does not exist" do
      it "returns 404" do
        post "/inventory/99999/adjust", params: { change: 1 }, as: :json

        expect(response).to have_http_status(:not_found)
      end
    end
  end

  describe "POST /inventory/bulk_upload" do
    let(:csv_file) do
      file = Tempfile.new(["test", ".csv"])
      file.write("sku,change,reason\nTEST-001,5,restock\nTEST-002,-2,picked\n")
      file.rewind
      file
    end

    after do
      csv_file.close
      csv_file.unlink
    end

    it "enqueues the bulk stock CSV job" do
      expect {
        post "/inventory/bulk_upload", params: { file: csv_file }
      }.to have_enqueued_job(BulkStockCsvJob)
    end

    it "returns 202 Accepted" do
      post "/inventory/bulk_upload", params: { file: csv_file }

      expect(response).to have_http_status(:accepted)
      json = JSON.parse(response.body)
      expect(json["success"]).to be true
      expect(json["message"]).to include("queued")
    end

    context "when no file is provided" do
      it "returns 400 Bad Request" do
        post "/inventory/bulk_upload"

        expect(response).to have_http_status(:bad_request)
        json = JSON.parse(response.body)
        expect(json["error"]).to eq("No file provided")
      end
    end
  end

  describe "GET /inventory/scan" do
    it "returns success" do
      get "/inventory/scan"

      expect(response).to have_http_status(:ok)
    end
  end
end


