# frozen_string_literal: true

FactoryBot.define do
  factory :stock_audit do
    association :product
    change { Faker::Number.between(from: -10, to: 10) }
    quantity_before { Faker::Number.between(from: 0, to: 100) }
    quantity_after { |audit| audit.quantity_before + audit.change }
    reason { "test adjustment" }
    user { nil }
  end
end


