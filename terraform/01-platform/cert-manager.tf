resource "helm_release" "cert_manager" {
  name       = "cert-manager"
  namespace  = "cert-manager"
  repository = "https://charts.jetstack.io"
  chart      = "cert-manager"
  version    = var.chart_versions.cert_manager

  values = [file("${local.manifests}/cert-manager/values.yaml")]

  depends_on = [kubectl_manifest.namespace]
}
