variable "kubeconfig" {
  description = "Chemin du kubeconfig."
  type        = string
  default     = "~/.kube/config"
}

variable "kube_context" {
  description = "Contexte du cluster de l'examen."
  type        = string
  default     = "examen-k8s"
}

# Versions figées pour que le déploiement soit reproductible.
variable "chart_versions" {
  description = "Versions des charts Helm."
  type        = map(string)
  default = {
    sealed_secrets        = "2.22.0"
    kube_prometheus_stack = "97.3.1"
    vault                 = "0.35.0"
    cert_manager          = "v1.22.0"
    ingress_nginx         = "4.15.1"
    opensearch            = "3.11.0"
    opensearch_dashboards = "3.10.0"
    fluent_bit            = "0.59.1"
  }
}
