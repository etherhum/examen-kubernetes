# La clé de déchiffrement est posée avant par scripts/sealed-key.sh : elle ne passe
# pas par Terraform pour ne pas finir en clair dans le state.
resource "helm_release" "sealed_secrets" {
  name       = "sealed-secrets"
  namespace  = "sealed-secrets"
  repository = "https://bitnami.github.io/sealed-secrets"
  chart      = "sealed-secrets"
  version    = var.chart_versions.sealed_secrets

  values = [yamlencode({
    # Une seule clé, celle du projet : pas de rotation, le dépôt resterait illisible
    keyrenewperiod = "0"
    resources = {
      requests = { cpu = "20m", memory = "32Mi" }
      limits   = { memory = "128Mi" }
    }
  })]

  depends_on = [kubectl_manifest.namespace]
}
