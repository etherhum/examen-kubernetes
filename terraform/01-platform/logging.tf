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

resource "kubectl_manifest" "fluent_bit_parsers" {
  yaml_body = file("${local.manifests}/logging/fluent-bit-custom-parsers.yaml")

  depends_on = [kubectl_manifest.namespace]
}

resource "helm_release" "fluent_bit" {
  name       = "fluent-bit"
  namespace  = "logging"
  repository = "https://fluent.github.io/helm-charts"
  chart      = "fluent-bit"
  version    = var.chart_versions.fluent_bit

  values = [file("${local.manifests}/logging/values-fluent-bit.yaml")]

  depends_on = [helm_release.opensearch, kubectl_manifest.fluent_bit_parsers]
}

resource "kubectl_manifest" "index_pattern" {
  yaml_body = file("${local.manifests}/logging/index-pattern-job.yaml")
  force_new = true

  wait_for {
    condition {
      type   = "Complete"
      status = "True"
    }
  }

  timeouts {
    create = "3m"
  }

  depends_on = [helm_release.opensearch_dashboards]
}
