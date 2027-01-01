resource "helm_release" "vault" {
  name       = "vault"
  namespace  = "vault"
  repository = "https://helm.releases.hashicorp.com"
  chart      = "vault"
  version    = var.chart_versions.vault

  values = [file("${local.manifests}/vault/values.yaml")]

  depends_on = [kubectl_manifest.namespace]
}
