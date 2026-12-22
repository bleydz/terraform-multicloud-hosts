# Which directory under targets/ to work on: docker, aws, gcp or azure
TARGET ?= docker
HOST   ?= web1

TARGETS := docker aws gcp azure
TF      := terraform -chdir=targets/$(TARGET)
KEY     := .keys/id_ed25519

# Only the free, local target skips Terraform's yes/no question.
ifeq ($(TARGET),docker)
APPROVE := -auto-approve
endif

.DEFAULT_GOAL := help
.PHONY: help keys init plan up inventory ssh test lint fmt e2e down clean

help: ## Show this help
	@grep -hE '^[a-z0-9-]+:.*## ' $(MAKEFILE_LIST) | awk -F ':.*## ' '{printf "  %-10s %s\n", $$1, $$2}'
	@echo "  Add TARGET=aws, gcp or azure to plan, up, inventory, ssh and down. The default is docker."

keys: $(KEY) ## Create the SSH key pair used for every host

$(KEY):
	mkdir -p .keys
	ssh-keygen -q -t ed25519 -N '' -C multicloud-hosts -f $@

init:
	$(TF) init -input=false

plan: keys init ## Show what would change
	$(TF) plan

up: keys init ## Create the hosts and write build/inventory.yml
	$(TF) apply $(APPROVE)
	@$(MAKE) --no-print-directory inventory

inventory: ## Rewrite build/inventory.yml from the current state
	@mkdir -p build
	@$(TF) output -raw ansible_inventory > build/inventory.yml
	@$(TF) output -raw ssh_config > build/ssh_config
	@echo "wrote build/inventory.yml for $(TARGET); service URL will be $$($(TF) output -raw service_url)"

ssh: ## Log in: make ssh HOST=web1 (add CMD='...' to run one command)
	@ssh -F build/ssh_config -i $(KEY) -o IdentitiesOnly=yes -o UserKnownHostsFile=build/known_hosts \
		-o StrictHostKeyChecking=accept-new -o LogLevel=ERROR $(HOST) $${CMD:+"$$CMD"}

test: keys ## Run every terraform test (no cloud account needed)
	terraform -chdir=modules/inventory init -input=false >/dev/null
	terraform -chdir=modules/inventory test
	@set -e; for t in $(TARGETS); do \
		echo "==> $$t"; \
		terraform -chdir=targets/$$t init -input=false >/dev/null; \
		terraform -chdir=targets/$$t validate; \
		terraform -chdir=targets/$$t test; \
	done

e2e: ## Create, check and destroy the Docker hosts for real
	tests/docker-e2e.sh

lint: ## Formatting, shared-file check, tflint and shellcheck
	terraform fmt -check -recursive
	scripts/check-contract.sh
	tflint --recursive --config "$(CURDIR)/.tflint.hcl"
	shellcheck scripts/*.sh tests/*.sh

fmt: ## Format the Terraform files
	terraform fmt -recursive

down: ## Destroy the hosts
	$(TF) destroy $(APPROVE)
	rm -rf build

clean: ## Remove provider downloads (state and keys are kept)
	rm -rf modules/*/.terraform targets/*/.terraform build
