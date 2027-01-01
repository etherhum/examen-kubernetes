resource "kubectl_manifest" "monitoring" {
  for_each = toset(["servicemonitor.yaml", "prometheusrule.yaml"])

  yaml_body = file("${local.manifests}/monitoring/${each.value}")
}

# Le sidecar de Grafana charge ce ConfigMap : pas d'import manuel.
# dashboard.json reprend celui du sujet, avec un uid fixe (URL stable) et le filtre
# "Exclure /health et /ready" corrigé (Grafana exige des espaces autour de ":").
resource "kubectl_manifest" "dashboard" {
  yaml_body = yamlencode({
    apiVersion = "v1"
    kind       = "ConfigMap"
    metadata = {
      name      = "backend-dashboard"
      namespace = "monitoring"
      labels    = { grafana_dashboard = "1" }
    }
    data = {
      "backend.json" = file("${local.manifests}/monitoring/dashboard.json")
    }
  })
}
