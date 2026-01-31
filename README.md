# Redpanda Migrator Ansible Demo

Demonstrates Redpanda-to-Redpanda migration with SASL authentication, focusing on proper ACL configuration for schema registry migration.

> **Note**: This demo is based on SASL support added in the following PRs (currently in review):
> - [redpanda-ansible-collection PR #138](https://github.com/redpanda-data/redpanda-ansible-collection/pull/138) - Adds SASL authentication support to Ansible roles
> - [deployment-automation PR #243](https://github.com/redpanda-data/deployment-automation/pull/243) - Adds SASL support to deployment automation
>
> Until these PRs are merged and published to Ansible Galaxy, you must build and install the collection from source (instructions below).

## Problem Being Solved

This demo shows how to migrate topics and schemas between SASL-enabled Redpanda clusters using a dedicated non-superuser service account with granular ACLs.

**What gets migrated:**
- Topics (data, configurations, partitions)
- Schemas (with ID preservation via IMPORT mode)
- Consumer group offsets

**What is NOT migrated by this tool:**
- SASL users (must be created separately on target)
- ACLs (must be recreated on target)
- Roles (must be recreated on target)

The migrator service account needs specific ACLs:
- Schema Registry read permissions on source
- Schema Registry write permissions on target
- Kafka topic permissions for data migration

Without proper ACLs, migrations fail with "Forbidden (missing required ACLs)" errors.

## Architecture

```
┌─────────────────────┐     ┌─────────────────────┐     ┌─────────────────────┐
│   Source Cluster    │     │   Redpanda Connect  │     │   Target Cluster    │
│   (Ansible-deployed)│────▶│   Migrator 4.75.1   │────▶│   (Ansible-deployed)│
│   TLS + SASL        │     │   + Schema Sync     │     │   TLS + SASL        │
│   3 brokers         │     │                     │     │   3 brokers         │
└─────────────────────┘     └─────────────────────┘     └─────────────────────┘
```

## Prerequisites

- GCP project with appropriate permissions
- Terraform >= 1.0
- Ansible >= 2.14
- Python 3.9+
- Docker and Docker Compose
- `gcloud` CLI authenticated
- **Redpanda Ansible Collection** (see Dependencies section)

## Quick Start

```bash
# 1. Set passwords BEFORE deploying infrastructure
export SOURCE_ADMIN_PASSWORD="$(openssl rand -base64 16 | tr -dc 'a-zA-Z0-9' | head -c 16)"
export TARGET_ADMIN_PASSWORD="$(openssl rand -base64 16 | tr -dc 'a-zA-Z0-9' | head -c 16)"
export MIGRATOR_PASSWORD="$(openssl rand -base64 16 | tr -dc 'a-zA-Z0-9' | head -c 16)"

# Save passwords somewhere safe!
echo "SOURCE_ADMIN: $SOURCE_ADMIN_PASSWORD"
echo "TARGET_ADMIN: $TARGET_ADMIN_PASSWORD"
echo "MIGRATOR: $MIGRATOR_PASSWORD"

# 2. Deploy infrastructure (auto-generates .env and inventory files)
terraform -chdir=terraform/gcp init
terraform -chdir=terraform/gcp apply \
  -var='project_name=your-gcp-project' \
  -var='deployment_prefix=your-prefix' \
  -var='ssh_user=your-user' \
  -var='public_key_path=~/.ssh/your-key.pub' \
  -var='private_key_path=~/.ssh/your-key'

# 3. Source the generated .env (contains all IPs)
source .env

# 4. Build and install Ansible collection (not yet on Galaxy)
# Clone the repo and checkout the SASL PR branch
git clone https://github.com/redpanda-data/redpanda-ansible-collection.git /tmp/redpanda-ansible-collection
cd /tmp/redpanda-ansible-collection
git fetch origin pull/138/head:add-sasl
git checkout add-sasl

# Build the collection
ansible-galaxy collection build

# Install into this project's collections directory
cd -  # Return to demo directory
ansible-galaxy collection install /tmp/redpanda-ansible-collection/redpanda-cluster-*.tar.gz \
  -p ansible/collections --force
ansible-galaxy collection install community.general ansible.posix \
  -p ansible/collections --force

# 5. Deploy source cluster
export ANSIBLE_COLLECTIONS_PATH=$PWD/ansible/collections
ansible-playbook -i ansible/inventory/source.ini ansible/provision-source-cluster.yml

# 6. Deploy target cluster
ansible-playbook -i ansible/inventory/target.ini ansible/provision-target-cluster.yml

# 7. Setup migrator user with proper ACLs (uses combined inventory)
ansible-playbook -i ansible/inventory/hosts.ini ansible/setup-migrator-user.yml

# 8. Load test schemas (uses combined inventory for source[0] group)
ansible-playbook -i ansible/inventory/hosts.ini ansible/load-test-schemas.yml

# 9. Enable IMPORT mode on target Schema Registry
ssh -i ~/.ssh/your-key user@$TARGET_0_IP \
  "curl -sk -X PUT -u admin:\$TARGET_ADMIN_PASSWORD \
    -H 'Content-Type: application/json' \
    -d '{\"mode\": \"IMPORT\"}' \
    https://\$(hostname -I | awk '{print \$1}'):8081/mode"

# 10. Copy CA certs to migrator directory
mkdir -p migrator/certs
cp ansible/certs/*.crt migrator/certs/

# 11. Start the migrator
cd migrator
docker compose up -d
docker logs -f redpanda-migrator  # Watch for schema sync messages

# 12. Verify migration (in another terminal)
# Count schemas on source
ssh -i ~/.ssh/your-key user@$SOURCE_0_IP \
  "curl -sk -u admin:\$SOURCE_ADMIN_PASSWORD \
    https://\$(hostname -I | awk '{print \$1}'):8081/subjects | jq length"

# Count schemas on target (should match source)
ssh -i ~/.ssh/your-key user@$TARGET_0_IP \
  "curl -sk -u admin:\$TARGET_ADMIN_PASSWORD \
    https://\$(hostname -I | awk '{print \$1}'):8081/subjects | jq length"

# 13. Disable IMPORT mode after migration is complete
ssh -i ~/.ssh/your-key user@$TARGET_0_IP \
  "curl -sk -X PUT -u admin:\$TARGET_ADMIN_PASSWORD \
    -H 'Content-Type: application/json' \
    -d '{\"mode\": \"READWRITE\"}' \
    https://\$(hostname -I | awk '{print \$1}'):8081/mode"

# 14. Stop migrator
docker compose down
```

## Important Notes

### Inventory Structure

The Redpanda Ansible roles expect a group named `[redpanda]`. This demo uses **separate inventory files** for source and target clusters:
- `ansible/inventory/source.ini` - Source cluster with `[redpanda]` group
- `ansible/inventory/target.ini` - Target cluster with `[redpanda]` group
- `ansible/inventory/hosts.ini` - Combined inventory with `[source]` and `[target]` groups

**Important**: Inventory hostnames must be **IP addresses**, not human-readable names, because the `demo_certs` role uses `inventory_hostname` in certificate SANs.

### TLS Certificate Structure

The `demo_certs` role expects certificates in `tls/ca/` relative to the playbook directory. Both clusters share the same CA for simplicity in this demo.

## Directory Structure

```
redpanda-migrator-ansible-demo/
├── README.md                           # This file
├── TROUBLESHOOTING.md                  # Common issues and fixes
├── Makefile                            # Orchestration commands
├── .env                                # Auto-generated by Terraform
│
├── terraform/gcp/
│   ├── main.tf                         # 6 VMs (3 source, 3 target)
│   ├── variables.tf
│   ├── outputs.tf
│   ├── source-inventory.tpl           # Template for source inventory
│   ├── target-inventory.tpl           # Template for target inventory
│   └── inventory.tpl                   # Template for combined inventory
│
├── ansible/
│   ├── requirements.yml                # Collection dependencies
│   ├── inventory/
│   │   ├── source.ini                  # Source cluster (auto-generated)
│   │   ├── target.ini                  # Target cluster (auto-generated)
│   │   └── hosts.ini                   # Combined (auto-generated)
│   │
│   ├── provision-source-cluster.yml    # Deploy source cluster
│   ├── provision-target-cluster.yml    # Deploy target cluster
│   ├── setup-migrator-user.yml         # Create migrator SASL user + ACLs
│   ├── load-test-schemas.yml           # Generate 10k+ test schemas
│   └── verify-migration.yml            # Verify schema migration
│
├── migrator/
│   ├── docker-compose.yml              # Run migrator container
│   ├── config/migrator-config.yaml     # Migrator configuration
│   └── scripts/
│
└── scripts/
    └── generate-schemas.py             # Standalone schema generator
```

## Key ACLs for Migration

### Consider Using a Superuser Instead

This demo creates a dedicated non-superuser `migrator` account with granular ACLs. However, **in practice, using a superuser is often simpler and recommended** because:

1. The migrator requires so many permissions (read/write all topics, cluster operations, transactional IDs, schema registry read/write/describe_configs/alter_configs) that it's effectively a superuser anyway
2. Adding a user to the superusers list is a single configuration change:
   ```yaml
   # In redpanda.yaml
   redpanda:
     superusers:
       - admin
       - migrator  # Just add the migrator user here
   ```
3. Superusers bypass all ACL checks, eliminating the "missing ACLs" errors that are common during migration setup

**When to use granular ACLs**: If you have strict security requirements that mandate least-privilege access, or if you need audit trails showing exactly what permissions were granted.

**When to use superuser**: For most migrations, especially one-time migrations where the migrator account will be removed afterward.

---

### Granular ACL Approach (This Demo)

**CRITICAL**: The migrator requires BOTH Kafka ACLs AND Schema Registry ACLs. This is the most common misconfiguration.

### Source Cluster (Read Access)

**Kafka ACLs:**
```bash
# Topics - read all
rpk acl create --allow-principal User:migrator --operation read,describe --topic '*'

# Consumer group - MUST be exact match, not prefix
rpk acl create --allow-principal User:migrator --operation read --group 'redpanda-migrator'

# Cluster metadata
rpk acl create --allow-principal User:migrator --operation describe --cluster

# Internal _schemas topic (for SR)
rpk acl create --allow-principal User:migrator --operation read,describe --topic '_schemas'
```

**Schema Registry ACLs** (separate from Kafka ACLs!):
```bash
# Subject ACLs - read schemas
rpk security acl create --allow-principal User:migrator \
  --operation read,describe \
  --registry-subject '*' \
  -X registry.hosts=PRIVATE_IP:8081 \
  -X registry.tls.enabled=true \
  -X registry.tls.insecure_skip_verify=true

# Global ACLs - CRITICAL: describe_configs needed to read /mode endpoint
rpk security acl create --allow-principal User:migrator \
  --operation describe_configs \
  --registry-global \
  -X registry.hosts=PRIVATE_IP:8081 \
  -X registry.tls.enabled=true \
  -X registry.tls.insecure_skip_verify=true
```

### Target Cluster (Write Access)

**Kafka ACLs:**
```bash
# Topics - write, create, alter
rpk acl create --allow-principal User:migrator \
  --operation write,create,describe,alter,alter-configs,describe-configs \
  --topic '*'

# Cluster operations
rpk acl create --allow-principal User:migrator \
  --operation create,describe,alter \
  --cluster

# Transactional ID
rpk acl create --allow-principal User:migrator \
  --operation write,describe \
  --transactional-id 'redpanda-migrator*'

# Internal _schemas topic
rpk acl create --allow-principal User:migrator \
  --operation read,write,describe,create \
  --topic '_schemas'
```

**Schema Registry ACLs** (for IMPORT mode):
```bash
# Subject ACLs - write schemas with preserved IDs
rpk security acl create --allow-principal User:migrator \
  --operation read,write,describe \
  --registry-subject '*' \
  -X registry.hosts=PRIVATE_IP:8081 \
  -X registry.tls.enabled=true \
  -X registry.tls.insecure_skip_verify=true

# Global ACLs - CRITICAL: describe_configs + alter_configs for /mode endpoint
# Without describe_configs, migrator fails with "fetch schema registry mode: Forbidden"
rpk security acl create --allow-principal User:migrator \
  --operation describe_configs,alter_configs \
  --registry-global \
  -X registry.hosts=PRIVATE_IP:8081 \
  -X registry.tls.enabled=true \
  -X registry.tls.insecure_skip_verify=true
```

### Common ACL Mistakes

1. **Missing Schema Registry ACLs**: Kafka topic ACLs on `_schemas` are NOT enough. You must also set SR-specific ACLs using `--registry-subject` and `--registry-global`.

2. **Consumer group prefix vs exact**: Using `redpanda-migrator*` (prefix) when the migrator uses exactly `redpanda-migrator` (literal).

3. **Wrong rpk flags for SR ACLs**: Must use `-X registry.hosts=IP:8081` when setting Schema Registry ACLs, otherwise rpk tries localhost.

4. **Missing DESCRIBE_CONFIGS on registry-global**: The `/mode` endpoint requires `describe_configs` operation, NOT just `describe`. Without this, the migrator fails with:
   ```
   "fetch schema registry mode: Forbidden (missing required ACLs)"
   ```

   **Required operations for Schema Registry ACLs:**
   | Endpoint | Operation Required |
   |----------|-------------------|
   | GET /mode | `describe_configs` on `--registry-global` |
   | PUT /mode | `alter_configs` on `--registry-global` |
   | GET /subjects | `describe` on `--registry-subject` |
   | POST /subjects/.../versions | `write` on `--registry-subject` |
   | GET /schemas/... | `read` on `--registry-subject` |

5. **Expected warnings with IMPORT mode**: When using a non-superuser with IMPORT mode, you may see warnings like:
   ```
   "schema subject=... could not be created (server error: Forbidden (missing required ACLs)) - using existing schema with the same ID"
   ```
   These warnings are **expected** and do not prevent successful migration. The migrator handles this gracefully by using existing schemas with matching IDs. All schemas will still be migrated with preserved IDs.

## Verifying Cluster Health

After deployment, verify clusters are healthy:

```bash
# Source cluster
ssh -i ~/.ssh/your-key user@SOURCE_IP \
  "sudo rpk cluster health \
    -X admin.hosts=PRIVATE_IP:9644 \
    -X admin.tls.enabled=true \
    -X admin.tls.insecure_skip_verify=true \
    -X user=admin \
    -X pass=\$SOURCE_ADMIN_PASSWORD"

# Target cluster
ssh -i ~/.ssh/your-key user@TARGET_IP \
  "sudo rpk cluster health \
    -X admin.hosts=PRIVATE_IP:9644 \
    -X admin.tls.enabled=true \
    -X admin.tls.insecure_skip_verify=true \
    -X user=admin \
    -X pass=\$TARGET_ADMIN_PASSWORD"
```

## Troubleshooting

### Internal Topics Error

You may see errors like:
```
"sync topics: create topic _schemas: TOPIC_AUTHORIZATION_FAILED"
```

This is expected - internal topics (`_schemas`, `__consumer_offsets`) are managed by Redpanda and should not be migrated. The migrator config excludes these by default using the regex `^[^_].*` (topics NOT starting with underscore).

## Dependencies

- **Redpanda 25.3.5-1**: The demo deploys this specific version on both clusters (use full version with debian release suffix for apt)
- **Redpanda Ansible Collection**: [PR #138](https://github.com/redpanda-data/redpanda-ansible-collection/pull/138) adds SASL support
- **Deployment Automation**: [PR #243](https://github.com/redpanda-data/deployment-automation/pull/243)
- **Redpanda Connect 4.75.1+**: For continuous schema syncing

## Cleanup

```bash
# 1. Stop migrator container
docker stop redpanda-migrator && docker rm redpanda-migrator

# 2. Destroy GCP infrastructure (use same variables as apply)
terraform -chdir=terraform/gcp destroy \
  -var='project_name=your-gcp-project' \
  -var='deployment_prefix=your-prefix' \
  -var='ssh_user=your-user' \
  -var='public_key_path=~/.ssh/your-key.pub' \
  -var='private_key_path=~/.ssh/your-key'

# 3. Clean local artifacts
rm -rf ansible/collections ansible/tls migrator/certs

# 4. Remove generated files (optional - keeps .env for reference)
rm -f ansible/inventory/source.ini ansible/inventory/target.ini ansible/inventory/hosts.ini
```
