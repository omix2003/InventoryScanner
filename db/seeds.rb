# frozen_string_literal: true

# Create sample products
Product.create!([
  { name: "Widget A", sku: "WID-001", stock: 10 },
  { name: "Widget B", sku: "WID-002", stock: 25 },
  { name: "Widget C", sku: "WID-003", stock: 5 },
  { name: "Gadget X", sku: "GAD-001", stock: 15 },
  { name: "Gadget Y", sku: "GAD-002", stock: 8 }
])

puts "Created #{Product.count} sample products"
