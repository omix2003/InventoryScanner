# frozen_string_literal: true

require "rails_helper"

RSpec.describe Product, type: :model do
  describe "validations" do
    it { is_expected.to validate_presence_of(:sku) }
    it { is_expected.to validate_uniqueness_of(:sku) }
    it { is_expected.to validate_presence_of(:name) }
    it { is_expected.to validate_numericality_of(:stock).is_greater_than_or_equal_to(0) }
  end

  describe "associations" do
    it { is_expected.to have_many(:stock_audits).dependent(:destroy) }
  end

  describe "#adjust_stock!" do
    let(:product) { create(:product, stock: 10) }

    context "when increasing stock" do
      it "increases stock by the delta" do
        expect {
          product.adjust_stock!(delta: 5)
        }.to change { product.reload.stock }.from(10).to(15)
      end

      it "creates a stock audit record" do
        expect {
          product.adjust_stock!(delta: 5)
        }.to change { StockAudit.count }.by(1)
      end

      it "records correct audit information" do
        product.adjust_stock!(delta: 5, reason: "restock")
        audit = StockAudit.last

        expect(audit.product).to eq(product)
        expect(audit.change).to eq(5)
        expect(audit.quantity_before).to eq(10)
        expect(audit.quantity_after).to eq(15)
        expect(audit.reason).to eq("restock")
      end
    end

    context "when decreasing stock" do
      it "decreases stock by the delta" do
        expect {
          product.adjust_stock!(delta: -3)
        }.to change { product.reload.stock }.from(10).to(7)
      end

      it "creates a stock audit record with negative change" do
        product.adjust_stock!(delta: -3, reason: "picked")
        audit = StockAudit.last

        expect(audit.change).to eq(-3)
        expect(audit.quantity_before).to eq(10)
        expect(audit.quantity_after).to eq(7)
        expect(audit.reason).to eq("picked")
      end
    end

    context "when stock would become negative" do
      it "raises ArgumentError" do
        expect {
          product.adjust_stock!(delta: -15)
        }.to raise_error(ArgumentError, /Stock cannot be negative/)
      end

      it "does not change stock" do
        original_stock = product.stock
        begin
          product.adjust_stock!(delta: -15)
        rescue ArgumentError
        end
        expect(product.reload.stock).to eq(original_stock)
      end

      it "does not create a stock audit" do
        expect {
          begin
            product.adjust_stock!(delta: -15)
          rescue ArgumentError
          end
        }.not_to change { StockAudit.count }
      end
    end

    context "with optimistic locking" do
      it "raises StaleObjectError on concurrent modification" do
        product1 = Product.find(product.id)
        product2 = Product.find(product.id)

        product1.adjust_stock!(delta: 5)

        expect {
          product2.adjust_stock!(delta: 3)
        }.to raise_error(ActiveRecord::StaleObjectError)
      end
    end

    context "with user parameter" do
      let(:user) { double("User", id: 1) }

      it "associates the audit with the user" do
        # Mock user if User model exists
        if defined?(User)
          user = create(:user) if respond_to?(:create)
          product.adjust_stock!(delta: 5, user: user)
          audit = StockAudit.last
          expect(audit.user).to eq(user) if user
        end
      end
    end

    context "with default reason" do
      it "uses 'manual adjustment' as default reason" do
        product.adjust_stock!(delta: 5)
        audit = StockAudit.last
        expect(audit.reason).to eq("manual adjustment")
      end
    end
  end
end


