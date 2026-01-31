#!/bin/bash
# Start the Redpanda migrator

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MIGRATOR_DIR="$(dirname "$SCRIPT_DIR")"

# Check required environment variables
if [[ -z "$MIGRATOR_PASSWORD" ]]; then
    echo "ERROR: MIGRATOR_PASSWORD environment variable is required"
    exit 1
fi

# Copy certificates if not already present
CERT_DIR="$MIGRATOR_DIR/certs"
ANSIBLE_CERT_DIR="$MIGRATOR_DIR/../ansible/certs"

if [[ ! -d "$CERT_DIR" ]]; then
    mkdir -p "$CERT_DIR"
fi

if [[ -f "$ANSIBLE_CERT_DIR/source-ca.crt" ]] && [[ ! -f "$CERT_DIR/source-ca.crt" ]]; then
    cp "$ANSIBLE_CERT_DIR/source-ca.crt" "$CERT_DIR/"
    echo "Copied source CA certificate"
fi

if [[ -f "$ANSIBLE_CERT_DIR/target-ca.crt" ]] && [[ ! -f "$CERT_DIR/target-ca.crt" ]]; then
    cp "$ANSIBLE_CERT_DIR/target-ca.crt" "$CERT_DIR/"
    echo "Copied target CA certificate"
fi

# Verify certificates exist
if [[ ! -f "$CERT_DIR/source-ca.crt" ]]; then
    echo "ERROR: source-ca.crt not found in $CERT_DIR"
    echo "Run 'make deploy-source' first to generate certificates"
    exit 1
fi

if [[ ! -f "$CERT_DIR/target-ca.crt" ]]; then
    echo "ERROR: target-ca.crt not found in $CERT_DIR"
    echo "Run 'make deploy-target' first to generate certificates"
    exit 1
fi

echo "Starting Redpanda Migrator..."
echo "Source brokers: ${SOURCE_BROKER_0:-source-0}, ${SOURCE_BROKER_1:-source-1}, ${SOURCE_BROKER_2:-source-2}"
echo "Target brokers: ${TARGET_BROKER_0:-target-0}, ${TARGET_BROKER_1:-target-1}, ${TARGET_BROKER_2:-target-2}"

cd "$MIGRATOR_DIR"
docker-compose up -d

echo ""
echo "Migrator started! Check status:"
echo "  docker-compose logs -f"
echo "  curl http://localhost:4195/ready"
