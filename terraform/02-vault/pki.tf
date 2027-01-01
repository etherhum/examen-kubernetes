resource "vault_mount" "pki" {
  path                  = "pki"
  type                  = "pki"
  description           = "Autorité de certification interne"
  max_lease_ttl_seconds = 315360000 # 10 ans, durée de la CA
}

# La clé privée de la CA est créée dans Vault et n'en sort jamais (type internal)
resource "vault_pki_secret_backend_root_cert" "root" {
  backend     = vault_mount.pki.path
  type        = "internal"
  common_name = "Examen Kubernetes Root CA"
  ttl         = "315360000"
  key_type    = "ec"
  key_bits    = 256
}

# N'autorise que app.localhost, sans sous-domaine
resource "vault_pki_secret_backend_role" "app_localhost" {
  backend            = vault_mount.pki.path
  name               = "app-localhost"
  issuer_ref         = vault_pki_secret_backend_root_cert.root.issuer_id
  allowed_domains    = ["app.localhost"]
  allow_bare_domains = true
  allow_subdomains   = false
  allow_ip_sans      = false
  key_type           = "ec"
  key_bits           = 256
  max_ttl            = 2592000 # 30 jours
}

resource "vault_policy" "cert_manager" {
  name   = "cert-manager"
  policy = <<-EOT
    # Signer des certificats avec ce rôle, et rien d'autre
    path "pki/sign/app-localhost" {
      capabilities = ["create", "update"]
    }
  EOT
}

# cert-manager se connecte avec un jeton court du ServiceAccount vault-issuer.
# L'audience est imposée par cert-manager : vault://<namespace>/<issuer>.
resource "vault_kubernetes_auth_backend_role" "cert_manager" {
  backend                          = vault_auth_backend.kubernetes.path
  role_name                        = "cert-manager"
  bound_service_account_names      = ["vault-issuer"]
  bound_service_account_namespaces = ["todolist"]
  audience                         = "vault://todolist/vault-pki"
  token_policies                   = [vault_policy.cert_manager.name]
  token_ttl                        = 300
}
