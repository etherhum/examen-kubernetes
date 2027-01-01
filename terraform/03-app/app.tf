locals {
  manifests = "${path.module}/../../manifests"

  # Un fichier = une ressource : Terraform applique tous les YAML de ces dossiers
  app_manifests = toset(flatten([
    for dir in ["backend", "frontend"] : [
      for file in fileset("${local.manifests}/${dir}", "*.yaml") : "${dir}/${file}"
    ]
  ]))
}

resource "kubectl_manifest" "app" {
  for_each = local.app_manifests

  yaml_body = file("${local.manifests}/${each.value}")
}
