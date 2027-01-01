# Opérateur CockroachDB : manifests officiels v2.18.8, copiés dans le dépôt.
data "kubectl_file_documents" "crdb_crds" {
  content = file("${local.manifests}/database/operator/crds.yaml")
}

data "kubectl_file_documents" "crdb_operator" {
  content = file("${local.manifests}/database/operator/operator.yaml")
}

resource "kubectl_manifest" "crdb_crds" {
  for_each = data.kubectl_file_documents.crdb_crds.manifests

  yaml_body         = each.value
  server_side_apply = true
}

resource "kubectl_manifest" "crdb_operator" {
  for_each = data.kubectl_file_documents.crdb_operator.manifests

  yaml_body = each.value

  depends_on = [kubectl_manifest.crdb_crds]
}

resource "kubectl_manifest" "database_secrets" {
  for_each = fileset("${local.manifests}/database", "sealedsecret-*.yaml")

  yaml_body = file("${local.manifests}/database/${each.value}")

  depends_on = [helm_release.sealed_secrets]
}

resource "kubectl_manifest" "crdb_cluster" {
  yaml_body = file("${local.manifests}/database/crdbcluster.yaml")

  depends_on = [kubectl_manifest.crdb_operator, kubectl_manifest.namespace]
}

