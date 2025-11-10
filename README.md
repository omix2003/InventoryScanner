# Inventory Scanner - Rails Application

A production-ready Ruby on Rails web application for inventory management with barcode scanning capabilities. This application extends a simple CRUD product app with inventory management, stock auditing, and camera-based barcode scanning.

## Features

- **Product Management**: Products with SKU, stock tracking, and optimistic locking
- **Stock Auditing**: Complete audit trail for every stock change
- **Barcode Scanning**: Camera-based barcode scanner using BarcodeDetector Web API with manual SKU entry fallback
- **Stock Adjustments**: Safe increment/decrement with concurrency protection
- **Bulk CSV Processing**: Asynchronous CSV processing via Sidekiq background jobs
- **RESTful API**: JSON API for all inventory operations

## Tech Stack

- **Ruby**: 3.2.x
- **Rails**: 7.0.x
- **Database**: PostgreSQL 15
- **Background Jobs**: Sidekiq with Redis 7
- **JavaScript**: Stimulus with BarcodeDetector API
- **Testing**: RSpec, FactoryBot, Faker

## Prerequisites

- Docker and Docker Compose (for local development)
- Ruby 3.2+ (if running without Docker)
- PostgreSQL 15
- Redis 7

## Local Development Setup

### Using Docker Compose (Recommended)

1. **Clone the repository**:
   ```bash
   git clone <repository-url>
   cd inventory-scanner
   ```

2. **Start the services**:
   ```bash
   docker-compose up -d
   ```

   This will start:
   - PostgreSQL database on port 5432
   - Redis on port 6379
   - Rails web server on port 3000
   - Sidekiq worker for background jobs

3. **Run database migrations** (if needed):
   ```bash
   docker-compose exec web bundle exec rails db:migrate
   ```

4. **Seed the database** (optional):
   ```bash
   docker-compose exec web bundle exec rails db:seed
   ```

5. **Access the application**:
   - Web interface: http://localhost:3000
   - Scanner UI: http://localhost:3000/inventory/scan

### Manual Setup (Without Docker)

1. **Install dependencies**:
   ```bash
   bundle install
   ```

2. **Set up environment variables**:
   Create a `.env` file (or set environment variables):
   ```
   RAILS_ENV=development
   DATABASE_URL=postgres://postgres:postgres@localhost:5432/inventory_development
   REDIS_URL=redis://localhost:6379/0
   ```

3. **Set up the database**:
   ```bash
   bundle exec rails db:create
   bundle exec rails db:migrate
   bundle exec rails db:seed
   ```

4. **Start Redis**:
   ```bash
   redis-server
   ```

5. **Start Sidekiq** (in a separate terminal):
   ```bash
   bundle exec sidekiq
   ```

6. **Start the Rails server**:
   ```bash
   bundle exec rails server
   ```

## Running Tests

### With Docker

```bash
docker-compose exec web bundle exec rspec
```

### Without Docker

```bash
bundle exec rspec
```

The test suite includes:
- Model specs (Product, StockAudit)
- Request specs (Inventory API endpoints)
- Job specs (BulkStockCsvJob)

## Running Sidekiq

### With Docker

Sidekiq runs automatically in the `sidekiq` service. View logs with:
```bash
docker-compose logs -f sidekiq
```

### Without Docker

```bash
bundle exec sidekiq
```

Access the Sidekiq web UI (if configured) at http://localhost:3000/sidekiq

## API Endpoints

### Inventory Endpoints

- `GET /inventory/scan` - Scanner UI page
- `POST /inventory/lookup` - Lookup product by SKU
  ```json
  { "sku": "TEST-001" }
  ```
- `GET /inventory/:id` - Get product details
- `POST /inventory/:id/adjust` - Adjust stock
  ```json
  { "change": -1, "reason": "picked" }
  ```
- `POST /inventory/bulk_upload` - Upload CSV for bulk processing
  - Accepts multipart file upload
  - CSV format: `sku,change,reason`

### Product Endpoints

- `POST /products` - Create a new product
  ```json
  {
    "product": {
      "name": "Widget",
      "sku": "W-100",
      "stock": 5
    }
  }
  ```

## Scanner UI

Access the barcode scanner at: http://localhost:3000/inventory/scan

### Features:
- **Camera Scanning**: Uses BarcodeDetector Web API (requires HTTPS or localhost)
- **Manual Entry**: Fallback SKU input field
- **Product Lookup**: Real-time product information display
- **Quick Actions**: Pick (-1) and Restock (+1) buttons
- **Product Creation**: Quick create form for unknown SKUs

### Security Note:
Camera access requires HTTPS in production. For local development, localhost is considered secure.

## CSV Bulk Upload Format

The CSV file should have the following format:

```csv
sku,change,reason
TEST-001,5,restock
TEST-002,-2,picked
UNKNOWN-01,1,restock
```

- `sku`: Product SKU (must exist in database)
- `change`: Integer change amount (positive for increase, negative for decrease)
- `reason`: Reason for the change (optional, defaults to "bulk upload")

Unknown SKUs are logged as warnings but processing continues.

## Database Schema

### Products
- `id` (primary key)
- `name` (string, required)
- `sku` (string, required, unique)
- `stock` (integer, default: 0, >= 0)
- `lock_version` (integer, for optimistic locking)
- `created_at`, `updated_at`

### Stock Audits
- `id` (primary key)
- `product_id` (foreign key)
- `change` (integer, required)
- `quantity_before` (integer, required)
- `quantity_after` (integer, required)
- `reason` (string, default: "")
- `user_id` (foreign key, optional)
- `created_at`, `updated_at`

## Concurrency Protection

The application uses optimistic locking to prevent race conditions:
- Each product has a `lock_version` field
- Stock adjustments use `with_lock` to ensure atomicity
- Concurrent modifications raise `ActiveRecord::StaleObjectError` (HTTP 409 Conflict)

## Background Jobs

Bulk CSV processing runs asynchronously via Sidekiq:
- Jobs are queued in Redis
- Processing continues even if individual rows fail
- Errors are logged for troubleshooting

## Deployment

### Production Considerations

1. **Environment Variables**:
   - `RAILS_ENV=production`
   - `DATABASE_URL` - PostgreSQL connection string
   - `REDIS_URL` - Redis connection string
   - `RAILS_MASTER_KEY` - Rails master key for encrypted credentials

2. **HTTPS**: Required for camera access in production

3. **Process Management**: Use a process manager (e.g., systemd, supervisor) to run:
   - Web server (Puma)
   - Sidekiq worker

4. **Database**: Use managed PostgreSQL (e.g., AWS RDS, Heroku Postgres)

5. **Redis**: Use managed Redis (e.g., AWS ElastiCache, Heroku Redis)

### Docker Production Build

```bash
docker build -t inventory-scanner:latest .
docker run -d \
  -p 3000:3000 \
  -e RAILS_ENV=production \
  -e DATABASE_URL=<your-database-url> \
  -e REDIS_URL=<your-redis-url> \
  -e RAILS_MASTER_KEY=<your-master-key> \
  inventory-scanner:latest
```

## Troubleshooting

### Camera Not Working
- Ensure you're using HTTPS or localhost
- Check browser permissions for camera access
- Use manual SKU entry as fallback

### CSV Upload Issues
- Verify CSV format matches expected structure
- Check Sidekiq logs for processing errors
- Ensure Redis is running and accessible

### Database Connection Issues
- Verify `DATABASE_URL` is correct
- Check PostgreSQL is running and accessible
- Run `rails db:migrate` to ensure schema is up to date

### Sidekiq Not Processing Jobs
- Verify Redis is running and `REDIS_URL` is correct
- Check Sidekiq logs for errors
- Ensure Sidekiq worker process is running

## Contributing

1. Create a feature branch: `git checkout -b feature/my-feature`
2. Make your changes
3. Write tests for new functionality
4. Ensure all tests pass: `bundle exec rspec`
5. Commit with descriptive messages
6. Push and create a pull request

## License

[Specify your license here]

## Support

For issues and questions, please open an issue in the repository.
