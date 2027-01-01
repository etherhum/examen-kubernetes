resource "helm_release" "opensearch" {
  name       = "opensearch"
  namespace  = "logging"
  repository = "https://opensearch-project.github.io/helm-charts"
  chart      = "opensearch"
  version    = var.chart_versions.opensearch
  timeout    = 600

  values = [file("${local.manifests}/logging/values-opensearch.yaml")]

  depends_on = [kubectl_manifest.namespace]
}

resource "helm_release" "opensearch_dashboards" {
  name       = "opensearch-dashboards"
  namespace  = "logging"
  repository = "https://opensearch-project.github.io/helm-charts"
  chart      = "opensearch-dashboards"
  version    = var.chart_versions.opensearch_dashboards
  timeout    = 600

  values = [file("${local.manifests}/logging/values-opensearch-dashboards.yaml")]

  depends_on = [helm_release.opensearch]
}

