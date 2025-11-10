# frozen_string_literal: true

FactoryBot.define do
  factory :product do
    name { Faker::Commerce.product_name }
    sku { "SKU-#{Faker::Alphanumeric.alphanumeric(number: 8).upcase}" }
    stock { Faker::Number.between(from: 0, to: 100) }
    lock_version { 0 }
  end
end


