#!/bin/bash
# Full teardown script

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"

echo "=========================================="
echo "  Redpanda Migrator Demo - Teardown      "
echo "=========================================="
echo ""

# Confirm teardown
read -p "This will destroy all resources. Continue? (y/N) " -n 1 -r
echo
if [[ ! $REPLY =~ ^[Yy]$ ]]; then
    echo "Cancelled."
    exit 0
fi

cd "$PROJECT_DIR"

# Step 1: Stop migrator
echo ""
echo "Step 1: Stopping migrator..."
make stop-migrator 2>/dev/null || echo "  Migrator not running"

# Step 2: Destroy infrastructure
echo ""
echo "Step 2: Destroying GCP infrastructure..."
make infra-destroy

# Step 3: Clean local artifacts
echo ""
echo "Step 3: Cleaning local artifacts..."
make clean

echo ""
echo "=========================================="
echo "  Teardown Complete!                     "
echo "=========================================="
