# Troubleshooting Guide

## Common Issues

### 1. Schema Registry ACL Errors

**Symptom:**
```
ERROR: Forbidden (missing required ACLs)
```

**Cause:** Migrator user lacks Schema Registry ACLs.

**Fix:** Ensure both Kafka ACLs AND Schema Registry ACLs are configured:

```bash
# Run the ACL setup playbook
make setup-migrator-user
```

The key ACLs often missed are:
- `subject:*:read` on source
- `subject:*:write` on target
- `global:read` on both
- `global:write` on target (for IMPORT mode)

### 2. IMPORT Mode Not Enabled

**Symptom:**
```
ERROR: Schema ID already exists
```
or schema IDs don't match between clusters.

**Cause:** Target Schema Registry is not in IMPORT mode.

**Fix:**
```bash
# Enable IMPORT mode
make enable-import-mode

# Or manually:
rpk cluster config set schema_registry_mode import --hosts target-0:9644
```

### 3. TLS Certificate Issues

**Symptom:**
```
ERROR: x509: certificate signed by unknown authority
```

**Cause:** Migrator doesn't have the correct CA certificates.

**Fix:** Ensure CA certificates are properly mounted:
```bash
# Check certs are mounted
docker exec migrator ls -la /etc/certs/

# Verify CA cert
openssl x509 -in /path/to/ca.crt -text -noout
```

### 4. SASL Authentication Failures

**Symptom:**
```
ERROR: SASL authentication failed
```

**Cause:** Incorrect credentials or mechanism mismatch.

**Fix:**
1. Verify the user exists:
   ```bash
   rpk acl user list --hosts source-0:9644
   ```

2. Check mechanism matches (SCRAM-SHA-256 vs SCRAM-SHA-512):
   ```yaml
   sasl:
     - mechanism: SCRAM-SHA-256  # Must match cluster config
   ```

### 5. Consumer Group Permission Denied

**Symptom:**
```
ERROR: Not authorized to access group: redpanda-migrator
```

**Cause:** Missing consumer group ACL.

**Fix:** Add consumer group ACL:
```yaml
sasl_acls:
  - principal: "User:migrator"
    resource_type: group
    resource_name: "redpanda-migrator"
    operation: read
    permission: allow
```

### 6. Topic Creation Failures on Target

**Symptom:**
```
ERROR: Not authorized to create topic
```

**Cause:** Missing cluster-level create permission.

**Fix:**
```yaml
sasl_acls:
  - principal: "User:migrator"
    resource_type: cluster
    operation: create
    permission: allow
```

### 7. Schema Sync Not Working

**Symptom:** Topics migrate but schemas don't appear on target.

**Cause:** Schema registry sync might not be configured or has connection issues.

**Fix:**
1. Check migrator logs:
   ```bash
   docker logs -f migrator 2>&1 | grep -i schema
   ```

2. Verify Schema Registry connectivity:
   ```bash
   curl -u migrator:$MIGRATOR_PASSWORD \
     --cacert /path/to/ca.crt \
     https://source-0:8081/subjects
   ```

3. Ensure interval is set in config:
   ```yaml
   output:
     redpanda_migrator:
       schema_registry:
         interval: 10s  # Required for continuous sync
   ```

### 8. Network Connectivity Issues

**Symptom:**
```
ERROR: dial tcp: i/o timeout
```

**Fix:**
1. Check firewall rules allow traffic on ports:
   - 9092 (Kafka)
   - 9644 (Admin API)
   - 8081 (Schema Registry)

2. Verify from migrator container:
   ```bash
   docker exec migrator nc -zv source-0 9092
   docker exec migrator nc -zv target-0 9092
   ```

### 9. Large Schema Migration Timeouts

**Symptom:** Migration stalls with 10k+ schemas.

**Fix:** Increase timeouts and batch sizes:
```yaml
input:
  redpanda_migrator:
    schema_registry:
      request_timeout: 60s

output:
  redpanda_migrator:
    schema_registry:
      request_timeout: 60s
      max_retries: 5
```

### 10. Schema ID Gaps After Migration

**Symptom:** Some schema IDs missing on target.

**Cause:** Schemas may have been deleted on source, but IDs are preserved.

**Note:** This is expected behavior. Schema Registry preserves ID gaps for tombstoned schemas.

## Verification Commands

### Check Schema Counts
```bash
# Source
curl -s -u admin:$SOURCE_ADMIN_PASSWORD \
  --cacert certs/source-ca.crt \
  https://source-0:8081/subjects | jq '. | length'

# Target
curl -s -u admin:$TARGET_ADMIN_PASSWORD \
  --cacert certs/target-ca.crt \
  https://target-0:8081/subjects | jq '. | length'
```

### Compare Specific Schema
```bash
SUBJECT="your-topic-value"

# Source
curl -s -u admin:$SOURCE_ADMIN_PASSWORD \
  --cacert certs/source-ca.crt \
  "https://source-0:8081/subjects/${SUBJECT}/versions/latest" | jq .

# Target
curl -s -u admin:$TARGET_ADMIN_PASSWORD \
  --cacert certs/target-ca.crt \
  "https://target-0:8081/subjects/${SUBJECT}/versions/latest" | jq .
```

### List ACLs
```bash
# Kafka ACLs
rpk acl list --hosts source-0:9092 \
  --tls-enabled --tls-truststore certs/source-ca.crt \
  --user admin --password $SOURCE_ADMIN_PASSWORD --sasl-mechanism SCRAM-SHA-256

# Schema Registry ACLs
rpk security acl list --schema-registry --hosts source-0:8081 \
  --tls-enabled --tls-truststore certs/source-ca.crt \
  --user admin --password $SOURCE_ADMIN_PASSWORD
```

## Getting Help

1. Check migrator logs: `docker logs -f migrator`
2. Check Redpanda logs: `journalctl -u redpanda -f`
3. Enable debug logging in migrator:
   ```yaml
   logger:
     level: DEBUG
   ```
