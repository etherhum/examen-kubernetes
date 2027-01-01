# --- Méthode d'authentification : un pod s'identifie avec son ServiceAccount ---
# Vault vérifie le jeton auprès de l'API Kubernetes (TokenReview), sans token statique.
resource "vault_auth_backend" "kubernetes" {
  type        = "kubernetes"
  description = "Connexion des pods avec leur ServiceAccount"
}

resource "vault_kubernetes_auth_backend_config" "cluster" {
  backend         = vault_auth_backend.kubernetes.path
  kubernetes_host = "https://kubernetes.default.svc"
}

resource "vault_policy" "todolist" {
  name   = "todolist"
  policy = <<-EOT
    # Credentials CockroachDB en lecture seule
    path "database/creds/ro" {
      capabilities = ["read"]
    }
  EOT
}

resource "vault_kubernetes_auth_backend_role" "todolist" {
  backend                          = vault_auth_backend.kubernetes.path
  role_name                        = "todolist"
  bound_service_account_names      = ["todolist"]
  bound_service_account_namespaces = ["todolist"]
  token_policies                   = [vault_policy.todolist.name]
  token_ttl                        = 3600
}

# --- Secrets engine : Vault émet des jetons Kubernetes temporaires ---
# Les droits de Vault sont limités au ServiceAccount todolist (manifests/vault/).
resource "vault_kubernetes_secret_backend" "cluster" {
  path                      = "kubernetes"
  description               = "Jetons Kubernetes temporaires"
  kubernetes_host           = "https://kubernetes.default.svc"
  default_lease_ttl_seconds = 3600
  max_lease_ttl_seconds     = 86400
}

resource "vault_kubernetes_secret_backend_role" "pod_creator" {
  backend                       = vault_kubernetes_secret_backend.cluster.path
  name                          = "pod-creator"
  allowed_kubernetes_namespaces = ["todolist"]
  service_account_name          = "todolist"
  token_default_ttl             = 600
  token_max_ttl                 = 3600
}
