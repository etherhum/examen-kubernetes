terraform {
  required_version = ">= 1.11"

  required_providers {
    helm = {
      source  = "hashicorp/helm"
      version = "~> 3.3"
    }
    # kubectl_manifest applique les YAML de manifests/ tels quels. Contrairement à
    # kubernetes_manifest, il n'exige pas que les CRD existent au moment du plan.
    kubectl = {
      source  = "alekc/kubectl"
      version = "~> 3.0"
    }
  }
}

provider "helm" {
  kubernetes = {
    config_path    = pathexpand(var.kubeconfig)
    config_context = var.kube_context
  }
}

provider "kubectl" {
  config_path    = pathexpand(var.kubeconfig)
  config_context = var.kube_context
}
