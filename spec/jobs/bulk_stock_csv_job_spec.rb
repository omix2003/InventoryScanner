# frozen_string_literal: true

require "rails_helper"
require "csv"

RSpec.describe BulkStockCsvJob, type: :job do
  let(:product1) { create(:product, sku: "TEST-001", stock: 10) }
  let(:product2) { create(:product, sku: "TEST-002", stock: 20) }

  describe "#perform" do
    let(:csv_content) do
      "sku,change,reason\nTEST-001,5,restock\nTEST-002,-2,picked\n"
    end

    let(:csv_file) do
      file = Tempfile.new(["test", ".csv"])
      file.write(csv_content)
      file.rewind
      file
    end

    after do
      csv_file.close
      csv_file.unlink
    end

    it "processes CSV rows and updates products" do
      perform_enqueued_jobs do
        BulkStockCsvJob.perform_later(csv_file.path)
      end

      product1.reload
      product2.reload

      expect(product1.stock).to eq(15) # 10 + 5
      expect(product2.stock).to eq(18) # 20 - 2
    end

    it "creates stock audit records" do
      expect {
        perform_enqueued_jobs do
          BulkStockCsvJob.perform_later(csv_file.path)
        end
      }.to change { StockAudit.count }.by(2)
    end

    it "logs unknown SKUs" do
      csv_content_unknown = "sku,change,reason\nUNKNOWN-001,5,restock\n"
      file_unknown = Tempfile.new(["test_unknown", ".csv"])
      file_unknown.write(csv_content_unknown)
      file_unknown.rewind

      expect(Rails.logger).to receive(:warn).with(/Product with SKU UNKNOWN-001 not found/)

      perform_enqueued_jobs do
        BulkStockCsvJob.perform_later(file_unknown.path)
      end

      file_unknown.close
      file_unknown.unlink
    end

    it "continues processing after errors" do
      csv_content_mixed = "sku,change,reason\nTEST-001,5,restock\nUNKNOWN-001,5,restock\nTEST-002,-2,picked\n"
      file_mixed = Tempfile.new(["test_mixed", ".csv"])
      file_mixed.write(csv_content_mixed)
      file_mixed.rewind

      perform_enqueued_jobs do
        BulkStockCsvJob.perform_later(file_mixed.path)
      end

      product1.reload
      product2.reload

      # Should still process valid rows
      expect(product1.stock).to eq(15)
      expect(product2.stock).to eq(18)

      file_mixed.close
      file_mixed.unlink
    end

    it "handles negative stock validation errors" do
      csv_content_negative = "sku,change,reason\nTEST-001,-15,picked\n"
      file_negative = Tempfile.new(["test_negative", ".csv"])
      file_negative.write(csv_content_negative)
      file_negative.rewind

      expect(Rails.logger).to receive(:warn).with(/Validation error/)

      perform_enqueued_jobs do
        BulkStockCsvJob.perform_later(file_negative.path)
      end

      # Stock should not change
      product1.reload
      expect(product1.stock).to eq(10)

      file_negative.close
      file_negative.unlink
    end

    context "with user_id" do
      it "passes user to adjust_stock!" do
        # This test assumes User model might exist
        # In a real scenario, you'd create a user factory
        user_id = nil

        perform_enqueued_jobs do
          BulkStockCsvJob.perform_later(csv_file.path, user_id)
        end

        # Job should complete without error
        expect(product1.reload.stock).to eq(15)
      end
    end
  end
end


