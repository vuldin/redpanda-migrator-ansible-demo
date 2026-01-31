.PHONY: all infra deploy-clusters deploy-source deploy-target setup-migrator-user \
        load-schemas enable-import-mode disable-import-mode start-migrator stop-migrator \
        monitor verify teardown clean help

# Configuration
TERRAFORM_DIR := terraform/gcp
ANSIBLE_DIR := ansible
MIGRATOR_DIR := migrator
SCRIPTS_DIR := scripts

# Default target
all: help

## Infrastructure

infra: ## Deploy GCP infrastructure with Terraform
	cd $(TERRAFORM_DIR) && terraform init && terraform apply

infra-plan: ## Preview infrastructure changes
	cd $(TERRAFORM_DIR) && terraform init && terraform plan

infra-destroy: ## Destroy GCP infrastructure
	cd $(TERRAFORM_DIR) && terraform destroy

## Ansible Setup

ansible-deps: ## Install Ansible collection dependencies
	cd $(ANSIBLE_DIR) && ansible-galaxy collection install -r requirements.yml -p ./collections --force
	cd $(ANSIBLE_DIR) && ansible-galaxy role install -r requirements.yml -p ./roles --force

## Cluster Deployment

deploy-clusters: deploy-source deploy-target ## Deploy both source and target clusters

deploy-source: ansible-deps ## Deploy source Redpanda cluster
	cd $(ANSIBLE_DIR) && ansible-playbook -i inventory/hosts.ini provision-source-cluster.yml

deploy-target: ansible-deps ## Deploy target Redpanda cluster
	cd $(ANSIBLE_DIR) && ansible-playbook -i inventory/hosts.ini provision-target-cluster.yml

## User and ACL Management

setup-migrator-user: ## Create migrator user and configure ACLs on both clusters
	cd $(ANSIBLE_DIR) && ansible-playbook -i inventory/hosts.ini setup-migrator-user.yml

## Schema Operations

load-schemas: ## Load 10k+ test schemas into source cluster
	cd $(ANSIBLE_DIR) && ansible-playbook -i inventory/hosts.ini load-test-schemas.yml

## Schema Registry Mode

enable-import-mode: ## Enable IMPORT mode on target Schema Registry
	@echo "Enabling IMPORT mode on target cluster..."
	rpk cluster config set schema_registry_mode import \
		--hosts $${TARGET_ADMIN_HOST:-target-0}:9644 \
		--tls-enabled --tls-truststore $(ANSIBLE_DIR)/certs/target-ca.crt \
		--user admin --password $${TARGET_ADMIN_PASSWORD} \
		--sasl-mechanism SCRAM-SHA-256

disable-import-mode: ## Disable IMPORT mode on target Schema Registry (set to READWRITE)
	@echo "Setting target Schema Registry to READWRITE mode..."
	rpk cluster config set schema_registry_mode readwrite \
		--hosts $${TARGET_ADMIN_HOST:-target-0}:9644 \
		--tls-enabled --tls-truststore $(ANSIBLE_DIR)/certs/target-ca.crt \
		--user admin --password $${TARGET_ADMIN_PASSWORD} \
		--sasl-mechanism SCRAM-SHA-256

## Migrator Operations

start-migrator: ## Start the Redpanda Connect migrator
	cd $(MIGRATOR_DIR) && docker-compose up -d

stop-migrator: ## Stop the migrator
	cd $(MIGRATOR_DIR) && docker-compose down

restart-migrator: stop-migrator start-migrator ## Restart the migrator

migrator-logs: ## View migrator logs
	cd $(MIGRATOR_DIR) && docker-compose logs -f

## Monitoring and Verification

monitor: ## Monitor migration progress
	$(MIGRATOR_DIR)/scripts/monitor-progress.sh

verify: ## Verify migration completed successfully
	cd $(ANSIBLE_DIR) && ansible-playbook -i inventory/hosts.ini verify-migration.yml

verify-schemas: ## Quick schema count comparison
	$(MIGRATOR_DIR)/scripts/verify-schemas.sh

## Full Workflows

setup-all: infra deploy-clusters setup-migrator-user ## Complete setup (infra + clusters + users)
	@echo "Setup complete! Next steps:"
	@echo "  1. make load-schemas"
	@echo "  2. make enable-import-mode"
	@echo "  3. make start-migrator"
	@echo "  4. make monitor"

migrate: enable-import-mode start-migrator ## Start migration (enable IMPORT mode + start migrator)
	@echo "Migration started! Run 'make monitor' to watch progress."

complete-migration: stop-migrator disable-import-mode verify ## Complete migration (stop migrator + disable IMPORT + verify)
	@echo "Migration completed and verified!"

## Cleanup

teardown: stop-migrator infra-destroy ## Full teardown (stop migrator + destroy infrastructure)
	@echo "Teardown complete."

clean: ## Remove local artifacts (collections, roles, certs)
	rm -rf $(ANSIBLE_DIR)/collections
	rm -rf $(ANSIBLE_DIR)/roles
	rm -rf $(ANSIBLE_DIR)/certs
	rm -rf $(MIGRATOR_DIR)/certs

## Help

help: ## Show this help message
	@echo "Redpanda Migrator Ansible Demo"
	@echo ""
	@echo "Usage: make [target]"
	@echo ""
	@echo "Targets:"
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | sort | awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-20s\033[0m %s\n", $$1, $$2}'
	@echo ""
	@echo "Quick Start:"
	@echo "  1. make setup-all        # Deploy infrastructure and clusters"
	@echo "  2. make load-schemas     # Load test data"
	@echo "  3. make migrate          # Start migration"
	@echo "  4. make monitor          # Watch progress"
	@echo "  5. make complete-migration  # Finalize"
	@echo "  6. make teardown         # Cleanup"
