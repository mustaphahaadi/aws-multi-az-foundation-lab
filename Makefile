SHELL := /bin/bash
.DEFAULT_GOAL := help

# Works with OpenTofu too: make up TF=tofu
TF      ?= terraform
ENV     ?= dev
REGION  ?= us-east-1
PROJECT ?= foundation-lab

# Tag = hash of the app's contents. Same code, same tag, so the immutable ECR
# repository never sees a conflicting push, and it works before the first commit.
IMAGE_TAG := $(shell find app -type f -not -name '*.pyc' | LC_ALL=C sort | xargs sha256sum | sha256sum | cut -c1-12)

BOOT      = $(TF) -chdir=bootstrap
INFRA     = $(TF) -chdir=infra
BOOT_VARS = -var project=$(PROJECT) -var region=$(REGION)
ECR_REPO  = $$($(BOOT) output -raw ecr_repository_url)
TF_VARS   = -var-file=envs/$(ENV).tfvars -var project=$(PROJECT) -var region=$(REGION) \
            -var container_image=$(ECR_REPO):$(IMAGE_TAG)

.PHONY: help up down plan bootstrap image init apply verify verify-live local fmt

help: ## Show this help
	@grep -hE '^[a-z-]+:.*## ' $(MAKEFILE_LIST) | awk -F ':.*## ' '{printf "  %-13s %s\n", $$1, $$2}'

up: bootstrap image init apply verify-live ## Create everything (ENV=dev|ha) and verify it

down: ## Destroy everything, including the state bucket and image repository
	$(INFRA) destroy -input=false -auto-approve $(TF_VARS)
	$(BOOT) destroy -input=false -auto-approve $(BOOT_VARS)

plan: init ## Show what `make up` would change
	$(INFRA) plan -input=false $(TF_VARS)

bootstrap: ## Create the state bucket and ECR repository
	$(BOOT) init -input=false
	$(BOOT) apply -input=false -auto-approve $(BOOT_VARS)

image: ## Build the app image and push it to ECR (skipped if the tag exists)
	@set -euo pipefail; \
	repo=$(ECR_REPO); \
	if aws ecr describe-images --region $(REGION) --repository-name $(PROJECT)/app \
	     --image-ids imageTag=$(IMAGE_TAG) >/dev/null 2>&1; then \
	  echo "Image $(IMAGE_TAG) already in ECR, skipping build."; \
	else \
	  aws ecr get-login-password --region $(REGION) \
	    | docker login --username AWS --password-stdin "$${repo%%/*}"; \
	  docker build --platform linux/amd64 -t "$$repo:$(IMAGE_TAG)" app; \
	  docker push "$$repo:$(IMAGE_TAG)"; \
	fi

init:
	$(INFRA) init -input=false -reconfigure \
	  -backend-config="bucket=$$($(BOOT) output -raw state_bucket)" \
	  -backend-config="region=$(REGION)" \
	  -backend-config="key=$(PROJECT)/$(ENV).tfstate"

apply:
	$(INFRA) apply -input=false -auto-approve $(TF_VARS)

verify: ## Static checks and tests: fmt, validate, terraform test (no AWS account needed)
	$(TF) fmt -check -recursive
	@$(BOOT) init -input=false -backend=false >/dev/null
	@$(INFRA) init -input=false -backend=false >/dev/null
	$(BOOT) validate
	$(INFRA) validate
	$(INFRA) test

verify-live: ## Check the running stack: health, AZ spread, private database
	@set -euo pipefail; \
	export REGION=$(REGION); \
	export ALB_URL=$$($(INFRA) output -raw alb_url); \
	export CLUSTER=$$($(INFRA) output -raw ecs_cluster); \
	export SERVICE=$$($(INFRA) output -raw ecs_service); \
	export DB_ID=$$($(INFRA) output -raw db_identifier); \
	echo "Waiting for the service to stabilise..."; \
	aws ecs wait services-stable --region $(REGION) --cluster "$$CLUSTER" --services "$$SERVICE"; \
	scripts/verify.sh

local: ## Run the app and a Postgres container locally on :8080
	docker compose -f app/compose.yaml up --build

fmt: ## Format all Terraform files
	$(TF) fmt -recursive
