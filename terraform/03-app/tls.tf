locals {
  cert_manager_manifests = setsubtract(
    fileset("${local.manifests}/cert-manager", "*.yaml"), ["values.yaml"]
  )
}

resource "kubectl_manifest" "cert_manager" {
  for_each = local.cert_manager_manifests

  yaml_body = file("${local.manifests}/cert-manager/${each.value}")
}
