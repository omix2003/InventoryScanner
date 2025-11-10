# frozen_string_literal: true

require "rails_helper"

RSpec.describe StockAudit, type: :model do
  describe "validations" do
    it { is_expected.to validate_presence_of(:change) }
    it { is_expected.to validate_presence_of(:quantity_before) }
    it { is_expected.to validate_presence_of(:quantity_after) }
    it { is_expected.to validate_presence_of(:reason) }
  end

  describe "associations" do
    it { is_expected.to belong_to(:product) }
    it { is_expected.to belong_to(:user).optional }
  end
end


