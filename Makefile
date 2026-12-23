NODES := k8s-lab-control-plane k8s-lab-worker k8s-lab-worker2
KUBECTL := kubectl --context kind-k8s-lab

.PHONY: help up stop start status reconcile lint test test-docs test-shop diagrams

help: ## Show all commands
	@grep -hE '^[a-z-]+:.*##' $(MAKEFILE_LIST) | awk -F ':.*## ' '{printf "%-12s %s\n", $$1, $$2}'

up: ## Build the whole lab from zero
	$(MAKE) -C k8s-lab-platform up
	$(MAKE) -C k8s-lab-shop image deploy
	$(MAKE) -C k8s-lab-analytics images deploy

stop: ## Stop the cluster, keep the data
	docker stop $(NODES)

start: ## Start the stopped cluster
	docker start $(NODES)
	until $(KUBECTL) get --raw /readyz >/dev/null 2>&1; do sleep 2; done
	$(KUBECTL) wait --for=condition=Ready nodes --all --timeout=120s

status: ## Show nodes, pods and memory
	$(MAKE) -C k8s-lab-platform status

reconcile: ## Compare orders and revenue in Postgres and ClickHouse
	scripts/reconcile.sh

lint: ## Check Python and Terraform
	uvx ruff@0.17.8 check .
	uvx ruff@0.17.8 format --check .
	terraform fmt -check -recursive k8s-lab-platform/terraform
	for dir in 00-basics 01-cluster 02-platform; do terraform -chdir=k8s-lab-platform/terraform/$$dir init -backend=false -input=false >/dev/null && terraform -chdir=k8s-lab-platform/terraform/$$dir validate || exit 1; done

test: test-docs test-shop ## Run all tests that need no cluster

test-docs: ## Check links and diagrams
	uvx pytest@9.2.0 -q tests

test-shop: ## Test the shop against a throwaway Postgres
	$(MAKE) -C k8s-lab-shop test

diagrams: ## Build the SVG diagrams from the specs
	python3 docs/diagrams/build.py
