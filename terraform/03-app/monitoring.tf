resource "kubectl_manifest" "monitoring" {
  for_each = toset(["servicemonitor.yaml", "prometheusrule.yaml"])

  yaml_body = file("${local.manifests}/monitoring/${each.value}")
}
