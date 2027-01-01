# Point d'entrée du projet. `make help` liste les commandes.
PROFILE ?= examen-k8s
export PROFILE
KUBECTL := kubectl --context $(PROFILE)

.DEFAULT_GOAL := help
.PHONY: help cluster images key platform vault app status destroy

help: ## Affiche cette aide
	@grep -hE '^[a-z-]+:.*##' $(MAKEFILE_LIST) | awk -F':.*## ' '{printf "  %-14s %s\n", $$1, $$2}'

cluster: ## Crée le cluster Minikube dédié
	./scripts/cluster.sh

images: ## Construit les images et les charge dans Minikube
	./scripts/images.sh

key: ## Installe la clé de déchiffrement Sealed Secrets dans le cluster
	./scripts/sealed-key.sh

platform: ## Couche 1 : namespaces, opérateurs et charts Helm
	./scripts/terraform.sh 01-platform

vault: ## Couche 2 : configuration de Vault
	./scripts/vault.sh

app: ## Couche 3 : application
	./scripts/terraform.sh 03-app

status: ## État des pods des namespaces du projet
	@$(KUBECTL) get pods -A | grep -v kube-system

destroy: ## Supprime le cluster Minikube du projet
	minikube delete --profile $(PROFILE)
