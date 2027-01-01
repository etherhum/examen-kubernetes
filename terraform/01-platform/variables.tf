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
