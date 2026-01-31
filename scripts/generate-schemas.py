#!/usr/bin/env python3
"""
Generate and register test Avro schemas in Redpanda Schema Registry.

Usage:
    python generate-schemas.py --sr-url https://localhost:8081 \
        --username admin --password secret \
        --ca-cert ./certs/ca.crt \
        --count 10000
"""

import argparse
import json
import random
import sys
import time
from concurrent.futures import ThreadPoolExecutor, as_completed
from typing import Optional

try:
    import requests
    import urllib3
except ImportError:
    print("ERROR: Required packages not installed.")
    print("Run: pip install requests urllib3")
    sys.exit(1)

# Disable SSL warnings for self-signed certs
urllib3.disable_warnings(urllib3.exceptions.InsecureRequestWarning)

# Field type templates for generating realistic schemas
FIELD_TYPES = [
    {"type": "string"},
    {"type": "int"},
    {"type": "long"},
    {"type": "float"},
    {"type": "double"},
    {"type": "boolean"},
    {"type": "bytes"},
    {"type": ["null", "string"], "default": None},
    {"type": ["null", "int"], "default": None},
    {"type": ["null", "long"], "default": None},
    {"type": ["null", "boolean"], "default": None},
    {"type": {"type": "array", "items": "string"}},
    {"type": {"type": "array", "items": "int"}},
    {"type": {"type": "map", "values": "string"}},
    {"type": {"type": "map", "values": "int"}},
]

# Domain-specific field name components for realistic schemas
DOMAINS = ["user", "customer", "order", "product", "transaction",
           "event", "message", "record", "data", "item",
           "account", "payment", "shipping", "inventory", "price",
           "session", "request", "response", "metric", "log"]

ATTRIBUTES = ["id", "name", "email", "address", "phone",
              "timestamp", "date", "amount", "quantity", "status",
              "type", "code", "description", "value", "count",
              "created", "updated", "deleted", "active", "enabled"]


def generate_field_name() -> str:
    """Generate a realistic field name."""
    return f"{random.choice(DOMAINS)}_{random.choice(ATTRIBUTES)}"


def generate_schema(namespace: str, name: str, num_fields: Optional[int] = None) -> dict:
    """Generate a random Avro schema with realistic structure."""
    if num_fields is None:
        num_fields = random.randint(5, 20)

    fields = []
    used_names = set()

    # Always include an ID field first
    fields.append({
        "name": "id",
        "type": "string",
        "doc": "Unique identifier"
    })
    used_names.add("id")

    # Always include a timestamp
    fields.append({
        "name": "event_timestamp",
        "type": "long",
        "doc": "Event timestamp in milliseconds"
    })
    used_names.add("event_timestamp")

    # Generate random fields
    for _ in range(num_fields - 2):
        # Generate unique field name
        field_name = generate_field_name()
        counter = 1
        while field_name in used_names:
            field_name = f"{generate_field_name()}_{counter}"
            counter += 1
        used_names.add(field_name)

        field_type = random.choice(FIELD_TYPES).copy()
        field = {"name": field_name}
        field.update(field_type)

        # Occasionally add documentation
        if random.random() < 0.3:
            field["doc"] = f"The {field_name.replace('_', ' ')}"

        fields.append(field)

    return {
        "type": "record",
        "namespace": namespace,
        "name": name,
        "doc": f"Auto-generated schema for {name}",
        "fields": fields
    }


def register_schema(session: requests.Session, sr_url: str, subject: str,
                    schema: dict, verify_ssl: bool = False) -> tuple:
    """
    Register a schema and return (subject, schema_id, success, error).
    """
    url = f"{sr_url}/subjects/{subject}/versions"
    payload = {"schema": json.dumps(schema)}

    try:
        response = session.post(url, json=payload, verify=verify_ssl, timeout=30)
        if response.status_code == 200:
            schema_id = response.json().get("id")
            return (subject, schema_id, True, None)
        else:
            return (subject, None, False, f"HTTP {response.status_code}: {response.text[:200]}")
    except requests.exceptions.Timeout:
        return (subject, None, False, "Request timeout")
    except Exception as e:
        return (subject, None, False, str(e)[:200])


def main():
    parser = argparse.ArgumentParser(
        description="Generate and register test Avro schemas",
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog="""
Examples:
  # Generate 100 schemas (default)
  python generate-schemas.py --sr-url https://localhost:8081 \\
      --username admin --password secret

  # Generate 10,000 schemas with custom namespace
  python generate-schemas.py --sr-url https://localhost:8081 \\
      --username admin --password secret \\
      --count 10000 --namespace com.mycompany.test

  # Use CA certificate for TLS verification
  python generate-schemas.py --sr-url https://localhost:8081 \\
      --username admin --password secret \\
      --ca-cert ./certs/ca.crt --verify-ssl
        """
    )
    parser.add_argument("--sr-url", required=True,
                        help="Schema Registry URL (e.g., https://localhost:8081)")
    parser.add_argument("--username", required=True,
                        help="Schema Registry username")
    parser.add_argument("--password", required=True,
                        help="Schema Registry password")
    parser.add_argument("--ca-cert",
                        help="CA certificate path for TLS")
    parser.add_argument("--count", type=int, default=100,
                        help="Number of topics (creates 2 schemas per topic: key + value)")
    parser.add_argument("--namespace", default="com.example.migration.test",
                        help="Avro namespace for schemas")
    parser.add_argument("--workers", type=int, default=10,
                        help="Number of parallel workers")
    parser.add_argument("--verify-ssl", action="store_true",
                        help="Verify SSL certificates (default: false for self-signed)")
    parser.add_argument("--dry-run", action="store_true",
                        help="Generate schemas without registering")

    args = parser.parse_args()

    print("=" * 60)
    print("  Redpanda Schema Generator")
    print("=" * 60)
    print(f"  Schema Registry: {args.sr_url}")
    print(f"  Namespace:       {args.namespace}")
    print(f"  Topic count:     {args.count}")
    print(f"  Total schemas:   {args.count * 2} (key + value per topic)")
    print(f"  Workers:         {args.workers}")
    print("=" * 60)
    print()

    # Create session with auth
    session = requests.Session()
    session.auth = (args.username, args.password)
    if args.ca_cert:
        session.verify = args.ca_cert

    # Generate schemas
    print("Generating schemas...")
    schemas_to_register = []

    for i in range(args.count):
        topic_name = f"test-topic-{i:06d}"
        schema_name_base = f"TestRecord{i:06d}"

        # Generate key schema (simpler, fewer fields)
        key_schema = generate_schema(
            args.namespace,
            f"{schema_name_base}Key",
            num_fields=random.randint(2, 4)
        )

        # Generate value schema (more complex)
        value_schema = generate_schema(
            args.namespace,
            f"{schema_name_base}Value",
            num_fields=random.randint(8, 20)
        )

        schemas_to_register.append((f"{topic_name}-key", key_schema))
        schemas_to_register.append((f"{topic_name}-value", value_schema))

    print(f"Generated {len(schemas_to_register)} schemas")

    if args.dry_run:
        print("\nDry run - not registering schemas")
        # Print a sample
        print("\nSample schema:")
        print(json.dumps(schemas_to_register[0][1], indent=2))
        return 0

    # Register schemas
    print("\nRegistering schemas...")
    total = len(schemas_to_register)
    success_count = 0
    error_count = 0
    start_time = time.time()

    with ThreadPoolExecutor(max_workers=args.workers) as executor:
        futures = {
            executor.submit(
                register_schema,
                session,
                args.sr_url,
                subject,
                schema,
                args.verify_ssl if args.ca_cert else False
            ): subject
            for subject, schema in schemas_to_register
        }

        for i, future in enumerate(as_completed(futures), 1):
            subject, schema_id, success, error = future.result()
            if success:
                success_count += 1
            else:
                error_count += 1
                if error_count <= 10:
                    print(f"  ERROR [{subject}]: {error}")

            # Progress update
            if i % 500 == 0 or i == total:
                elapsed = time.time() - start_time
                rate = i / elapsed if elapsed > 0 else 0
                print(f"  Progress: {i:,}/{total:,} "
                      f"({success_count:,} ok, {error_count:,} errors) "
                      f"- {rate:.1f} schemas/sec")

    elapsed = time.time() - start_time
    print()
    print("=" * 60)
    print(f"  Completed in {elapsed:.1f} seconds")
    print(f"  Success: {success_count:,}")
    print(f"  Errors:  {error_count:,}")
    print(f"  Rate:    {total / elapsed:.1f} schemas/sec")
    print("=" * 60)

    return 0 if error_count == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
