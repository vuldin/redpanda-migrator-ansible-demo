#!/bin/bash
# Quick schema verification between source and target

set -e

# Configuration - override with environment variables
SOURCE_SR_URL="${SOURCE_SR_URL:-https://source-0:8081}"
TARGET_SR_URL="${TARGET_SR_URL:-https://target-0:8081}"
SOURCE_USER="${SOURCE_USER:-admin}"
SOURCE_PASSWORD="${SOURCE_PASSWORD:-$SOURCE_ADMIN_PASSWORD}"
TARGET_USER="${TARGET_USER:-admin}"
TARGET_PASSWORD="${TARGET_PASSWORD:-$TARGET_ADMIN_PASSWORD}"
SOURCE_CA="${SOURCE_CA:-./certs/source-ca.crt}"
TARGET_CA="${TARGET_CA:-./certs/target-ca.crt}"

echo "=========================================="
echo "     Schema Verification Report          "
echo "=========================================="
echo ""

# Get source schema count
echo "Fetching source schemas from $SOURCE_SR_URL..."
SOURCE_SUBJECTS=$(curl -sf -u "$SOURCE_USER:$SOURCE_PASSWORD" \
    --cacert "$SOURCE_CA" \
    "$SOURCE_SR_URL/subjects" 2>/dev/null || echo "[]")

SOURCE_COUNT=$(echo "$SOURCE_SUBJECTS" | jq '. | length' 2>/dev/null || echo "ERROR")

# Get target schema count
echo "Fetching target schemas from $TARGET_SR_URL..."
TARGET_SUBJECTS=$(curl -sf -u "$TARGET_USER:$TARGET_PASSWORD" \
    --cacert "$TARGET_CA" \
    "$TARGET_SR_URL/subjects" 2>/dev/null || echo "[]")

TARGET_COUNT=$(echo "$TARGET_SUBJECTS" | jq '. | length' 2>/dev/null || echo "ERROR")

echo ""
echo "Results:"
echo "  Source schemas: $SOURCE_COUNT"
echo "  Target schemas: $TARGET_COUNT"
echo ""

if [[ "$SOURCE_COUNT" == "$TARGET_COUNT" ]]; then
    echo "Status: MATCH - All schemas migrated"
    exit 0
elif [[ "$SOURCE_COUNT" == "ERROR" ]] || [[ "$TARGET_COUNT" == "ERROR" ]]; then
    echo "Status: ERROR - Could not fetch schema counts"
    echo ""
    echo "Check:"
    echo "  - Schema Registry URLs are correct"
    echo "  - Credentials are correct"
    echo "  - CA certificates are in place"
    exit 1
else
    DIFF=$((SOURCE_COUNT - TARGET_COUNT))
    echo "Status: MISMATCH - $DIFF schemas not yet migrated"
    echo ""

    # Show missing schemas (first 10)
    echo "Missing schemas (first 10):"
    MISSING=$(comm -23 \
        <(echo "$SOURCE_SUBJECTS" | jq -r '.[]' | sort) \
        <(echo "$TARGET_SUBJECTS" | jq -r '.[]' | sort) | head -10)
    echo "$MISSING"

    exit 1
fi
