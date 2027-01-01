resource "kubectl_manifest" "ingress" {
  yaml_body = file("${local.manifests}/ingress/ingress.yaml")

  depends_on = [kubectl_manifest.cert_manager, kubectl_manifest.app]
}
