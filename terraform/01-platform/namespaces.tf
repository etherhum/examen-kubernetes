locals {
  manifests = "${path.module}/../../manifests"
}

resource "kubectl_manifest" "namespace" {
  for_each = fileset("${local.manifests}/namespaces", "*.yaml")

  yaml_body = file("${local.manifests}/namespaces/${each.value}")
}
