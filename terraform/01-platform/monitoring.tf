resource "kubectl_manifest" "grafana_admin" {
  yaml_body = file("${local.manifests}/monitoring/sealedsecret-grafana.yaml")

  depends_on = [helm_release.sealed_secrets]
}

# Le nom de release "prometheus" est celui attendu par le sujet (svc/prometheus-grafana).
# Il sert aussi de label de sélection aux ServiceMonitor et PrometheusRule.
resource "helm_release" "prometheus" {
  name       = "prometheus"
  namespace  = "monitoring"
  repository = "https://prometheus-community.github.io/helm-charts"
  chart      = "kube-prometheus-stack"
  version    = var.chart_versions.kube_prometheus_stack
  timeout    = 600

  values = [file("${local.manifests}/monitoring/values-kube-prometheus-stack.yaml")]

  depends_on = [kubectl_manifest.grafana_admin]
}
