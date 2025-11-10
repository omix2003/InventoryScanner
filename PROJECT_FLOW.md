# Inventory Scanner - Project Flow Documentation

## 📊 Overall Architecture Flow

```
┌─────────────────────────────────────────────────────────────────┐
│                         USER INTERFACE                          │
│  ┌──────────────────────────────────────────────────────────┐  │
│  │  Scanner UI (http://localhost:3000/inventory/scan)       │  │
│  │  - Camera barcode scanning                                │  │
│  │  - Manual SKU entry                                        │  │
│  │  - Product lookup & display                                │  │
│  │  - Quick stock adjustments                                 │  │
│  └──────────────────────────────────────────────────────────┘  │
└─────────────────────────────────────────────────────────────────┘
                            │
                            ▼
┌─────────────────────────────────────────────────────────────────┐
│                      RAILS APPLICATION                           │
│  ┌──────────────┐  ┌──────────────┐  ┌──────────────┐         │
│  │ Controllers  │  │    Models    │  │     Jobs     │         │
│  │              │  │              │  │              │         │
│  │ - Inventory  │  │ - Product    │  │ - BulkStock  │         │
│  │ - Products   │  │ - StockAudit │  │   CsvJob     │         │
│  └──────────────┘  └──────────────┘  └──────────────┘         │
└─────────────────────────────────────────────────────────────────┘
         │                    │                    │
         ▼                    ▼                    ▼
┌──────────────┐    ┌──────────────┐    ┌──────────────┐
│ PostgreSQL   │    │    Redis    │    │   Sidekiq    │
│  Database    │    │  Job Queue  │    │   Worker     │
└──────────────┘    └──────────────┘    └──────────────┘
```

## 🔄 Detailed Flow Breakdown

### 1. Barcode Scanner Flow (Frontend → Backend)

```
User Action
    │
    ├─▶ [Option A] Camera Scan
    │   │
    │   ├─▶ Browser requests camera permission
    │   ├─▶ BarcodeDetector API scans video stream
    │   ├─▶ Barcode detected → Extract SKU
    │   └─▶ Call lookupProduct(SKU)
    │
    └─▶ [Option B] Manual Entry
        │
        ├─▶ User types SKU in input field
        └─▶ Call lookupProduct(SKU)

    ▼
POST /inventory/lookup
    │
    ├─▶ InventoryController#lookup
    ├─▶ Product.find_by(sku: sku)
    │
    ├─▶ [Found] Return product JSON
    │   │
    │   └─▶ Display product info
    │       ├─▶ Show name, SKU, stock
    │       └─▶ Show Pick (-1) and Restock (+1) buttons
    │
    └─▶ [Not Found] Return 404
        │
        └─▶ Show "Create Product" form
```

### 2. Stock Adjustment Flow

```
User clicks "Pick" or "Restock" button
    │
    ▼
POST /inventory/:id/adjust
    │
    ├─▶ InventoryController#adjust
    ├─▶ Product.find(params[:id])
    │
    ▼
Product#adjust_stock!(delta: change, reason: reason)
    │
    ├─▶ with_lock (Optimistic Locking)
    │   │
    │   ├─▶ Get current stock
    │   ├─▶ Calculate new stock = current + delta
    │   │
    │   ├─▶ [Validation] Check if new stock >= 0
    │   │   │
    │   │   ├─▶ [Valid] Continue
    │   │   └─▶ [Invalid] Raise ArgumentError → Return 422
    │   │
    │   ├─▶ Update product.stock
    │   ├─▶ Save product (increments lock_version)
    │   │
    │   └─▶ Create StockAudit record
    │       ├─▶ quantity_before
    │       ├─▶ quantity_after
    │       ├─▶ change (delta)
    │       └─▶ reason
    │
    ├─▶ [Success] Return 200 with updated product & audit
    │
    └─▶ [Concurrency Conflict] ActiveRecord::StaleObjectError
        │
        └─▶ Return 409 Conflict
```

### 3. Bulk CSV Upload Flow

```
User uploads CSV file
    │
    ▼
POST /inventory/bulk_upload
    │
    ├─▶ InventoryController#bulk_upload
    ├─▶ Save uploaded file to Tempfile
    │
    ▼
BulkStockCsvJob.perform_later(file_path, user_id)
    │
    ├─▶ Job queued in Redis
    │
    └─▶ Sidekiq worker picks up job
        │
        ▼
BulkStockCsvJob#perform
    │
    ├─▶ CSV.foreach(file_path, headers: true)
    │   │
    │   ├─▶ For each row:
    │   │   │
    │   │   ├─▶ Extract: sku, change, reason
    │   │   ├─▶ Find product by SKU
    │   │   │
    │   │   ├─▶ [Found] Call product.adjust_stock!
    │   │   │   │
    │   │   │   └─▶ Create StockAudit
    │   │   │
    │   │   └─▶ [Not Found] Log warning, continue
    │   │
    │   └─▶ Continue processing next row
    │       (Errors don't stop processing)
    │
    └─▶ Log completion
```

### 4. Product Creation Flow

```
User enters product details in "Create Product" form
    │
    ▼
POST /products
    │
    ├─▶ ProductsController#create
    ├─▶ Product.new(product_params)
    │
    ├─▶ [Valid] product.save
    │   │
    │   ├─▶ Create Product record
    │   │   ├─▶ name
    │   │   ├─▶ sku (unique)
    │   │   └─▶ stock (default: 0)
    │   │
    │   └─▶ Return 201 Created with product JSON
    │
    └─▶ [Invalid] Return 422 with errors
```

### 5. Concurrency Protection Flow

```
Two users try to adjust same product simultaneously
    │
    ├─▶ User A: GET product (lock_version = 0)
    ├─▶ User B: GET product (lock_version = 0)
    │
    ├─▶ User A: adjust_stock!(delta: -5)
    │   │
    │   ├─▶ with_lock
    │   ├─▶ Update stock: 10 → 5
    │   ├─▶ Save (lock_version: 0 → 1)
    │   └─▶ Create StockAudit
    │
    └─▶ User B: adjust_stock!(delta: -3)
        │
        ├─▶ with_lock
        ├─▶ Tries to save with lock_version = 0
        │
        └─▶ ActiveRecord detects stale object
            │
            └─▶ Raises StaleObjectError
                │
                └─▶ Return 409 Conflict
                    │
                    └─▶ User B can retry with fresh data
```

## 📋 Data Models & Relationships

```
Product (1) ──────< (Many) StockAudit
    │
    ├─ id
    ├─ name
    ├─ sku (unique index)
    ├─ stock
    ├─ lock_version (optimistic locking)
    └─ timestamps

StockAudit
    ├─ id
    ├─ product_id (foreign key)
    ├─ change (integer, can be negative)
    ├─ quantity_before
    ├─ quantity_after
    ├─ reason (string)
    ├─ user_id (optional, for future Devise integration)
    └─ timestamps
```

## 🔐 Security & Validation Flow

```
Request comes in
    │
    ├─▶ CSRF token validation (Rails default)
    │
    ├─▶ Strong parameters (whitelist only allowed params)
    │
    ├─▶ Model validations
    │   ├─▶ Product: sku presence, uniqueness, stock >= 0
    │   └─▶ StockAudit: all required fields present
    │
    ├─▶ Business logic validations
    │   ├─▶ Stock cannot go negative
    │   └─▶ Optimistic locking prevents race conditions
    │
    └─▶ Error handling
        ├─▶ 400 Bad Request (missing file)
        ├─▶ 404 Not Found (product not found)
        ├─▶ 422 Unprocessable Entity (validation errors)
        └─▶ 409 Conflict (concurrent modification)
```

## 🚀 Startup Flow

```
1. Docker Compose starts services:
   ├─▶ PostgreSQL (port 5432)
   ├─▶ Redis (port 6379)
   ├─▶ Rails web server (port 3000)
   └─▶ Sidekiq worker

2. Rails application boots:
   ├─▶ Load configuration
   ├─▶ Connect to database
   ├─▶ Run migrations (if needed)
   ├─▶ Connect to Redis (for Sidekiq)
   └─▶ Start Puma web server

3. User accesses application:
   └─▶ http://localhost:3000/inventory/scan
```

## 📊 Request/Response Examples

### Lookup Product
```
Request:  POST /inventory/lookup
Body:     { "sku": "TEST-001" }

Response: 200 OK
Body:     {
            "found": true,
            "product": {
              "id": 1,
              "name": "Widget",
              "sku": "TEST-001",
              "stock": 10
            }
          }
```

### Adjust Stock
```
Request:  POST /inventory/1/adjust
Body:     { "change": -1, "reason": "picked" }

Response: 200 OK
Body:     {
            "success": true,
            "product": { "id": 1, "stock": 9, ... },
            "audit": {
              "change": -1,
              "quantity_before": 10,
              "quantity_after": 9,
              "reason": "picked"
            }
          }
```

## 🔄 Background Job Processing

```
CSV Upload → Controller → Job Queue (Redis) → Sidekiq Worker
                                                      │
                                                      ▼
                                              Process CSV rows
                                                      │
                                                      ├─▶ For each row:
                                                      │   ├─▶ Find product
                                                      │   ├─▶ Adjust stock
                                                      │   └─▶ Create audit
                                                      │
                                                      └─▶ Log results
```

## 🎯 Key Features Flow Summary

1. **Barcode Scanning**: Camera → BarcodeDetector API → SKU → Lookup → Display
2. **Stock Adjustment**: Button click → API call → Optimistic lock → Update → Audit
3. **Bulk Processing**: CSV upload → Queue job → Background processing → Log results
4. **Concurrency**: Multiple requests → Lock version check → Conflict detection → Retry
5. **Audit Trail**: Every change → StockAudit record → Complete history


