#!/bin/bash
# Full setup automation script

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"

echo "=========================================="
echo "  Redpanda Migrator Demo - Full Setup    "
echo "=========================================="
echo ""

# Check required environment variables
check_env() {
    local var_name="$1"
    if [[ -z "${!var_name}" ]]; then
        echo "ERROR: $var_name environment variable is required"
        return 1
    fi
}

echo "Checking environment variables..."
check_env "GCP_PROJECT" || exit 1
check_env "SOURCE_ADMIN_PASSWORD" || exit 1
check_env "TARGET_ADMIN_PASSWORD" || exit 1
check_env "MIGRATOR_PASSWORD" || exit 1

echo "  GCP_PROJECT: $GCP_PROJECT"
echo "  All required variables set"
echo ""

# Step 1: Deploy infrastructure
echo "Step 1: Deploying GCP infrastructure..."
cd "$PROJECT_DIR"
make infra

# Wait for infrastructure
echo "Waiting for infrastructure to be ready..."
sleep 30

# Step 2: Deploy source cluster
echo ""
echo "Step 2: Deploying source Redpanda cluster..."
make deploy-source

# Step 3: Deploy target cluster
echo ""
echo "Step 3: Deploying target Redpanda cluster..."
make deploy-target

# Step 4: Setup migrator user
echo ""
echo "Step 4: Setting up migrator user and ACLs..."
make setup-migrator-user

echo ""
echo "=========================================="
echo "  Setup Complete!                        "
echo "=========================================="
echo ""
echo "Next steps:"
echo "  1. Load test schemas:     make load-schemas"
echo "  2. Enable IMPORT mode:    make enable-import-mode"
echo "  3. Start migration:       make start-migrator"
echo "  4. Monitor progress:      make monitor"
echo "  5. Verify migration:      make verify"
echo "  6. Disable IMPORT mode:   make disable-import-mode"
echo ""
echo "Or run the full migration:"
echo "  make load-schemas && make migrate"
echo ""
