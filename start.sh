#!/bin/bash

# Quick start script for Inventory Scanner

echo "Starting Inventory Scanner with Docker Compose..."

# Check if Docker is running
if ! docker info > /dev/null 2>&1; then
    echo "Error: Docker is not running. Please start Docker first."
    exit 1
fi

# Start services
docker-compose up -d

echo ""
echo "Waiting for services to start..."
sleep 5

# Check if services are running
if docker-compose ps | grep -q "Up"; then
    echo ""
    echo "✅ Services are running!"
    echo ""
    echo "Access the application at:"
    echo "  - Web: http://localhost:3000"
    echo "  - Scanner: http://localhost:3000/inventory/scan"
    echo ""
    echo "View logs with: docker-compose logs -f"
    echo "Stop services with: docker-compose down"
else
    echo "❌ Some services failed to start. Check logs with: docker-compose logs"
fi


