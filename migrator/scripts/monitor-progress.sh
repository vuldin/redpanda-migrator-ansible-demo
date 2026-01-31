#!/bin/bash
# Monitor migration progress

set -e

MIGRATOR_URL="${MIGRATOR_URL:-http://localhost:4195}"

echo "=========================================="
echo "     Redpanda Migration Monitor          "
echo "=========================================="
echo ""

# Check if migrator is running
if ! curl -sf "$MIGRATOR_URL/ready" > /dev/null 2>&1; then
    echo "ERROR: Migrator is not running or not ready"
    echo "Start it with: make start-migrator"
    exit 1
fi

echo "Migrator Status: RUNNING"
echo ""

# Get metrics
echo "Fetching metrics..."
METRICS=$(curl -sf "$MIGRATOR_URL/metrics" 2>/dev/null || echo "")

if [[ -n "$METRICS" ]]; then
    echo ""
    echo "Input Metrics:"
    echo "$METRICS" | grep -E "^input_" | head -20 || echo "  No input metrics yet"

    echo ""
    echo "Output Metrics:"
    echo "$METRICS" | grep -E "^output_" | head -20 || echo "  No output metrics yet"

    echo ""
    echo "Schema Registry Metrics:"
    echo "$METRICS" | grep -i schema | head -10 || echo "  No schema metrics yet"
fi

echo ""
echo "=========================================="
echo ""
echo "Continuous monitoring: watch -n 5 '$0'"
echo "View logs: docker-compose -f migrator/docker-compose.yml logs -f"
