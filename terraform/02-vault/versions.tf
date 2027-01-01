terraform {
  required_version = ">= 1.11"

  required_providers {
    vault = {
      source  = "hashicorp/vault"
      version = "~> 5.14"
    }
  }
}

# Adresse et token viennent de VAULT_ADDR et VAULT_TOKEN (voir scripts/vault.sh)
provider "vault" {}
