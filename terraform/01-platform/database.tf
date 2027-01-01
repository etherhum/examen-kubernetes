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

# Le script du sujet reste dans resources/ : il est monté dans le Job, sans copie.
resource "kubectl_manifest" "init_db_script" {
  yaml_body = yamlencode({
    apiVersion = "v1"
    kind       = "ConfigMap"
    metadata   = { name = "init-db-script", namespace = "db" }
    data       = { "init_db.py" = file("${path.module}/../../resources/init_db.py") }
  })

  depends_on = [kubectl_manifest.namespace]
}

resource "kubectl_manifest" "database_init" {
  yaml_body = file("${local.manifests}/database/init-job.yaml")
  force_new = true # un Job est immuable : toute modification le recrée

  wait_for {
    condition {
      type   = "Complete"
      status = "True"
    }
  }

  timeouts {
    create = "3m"
  }

  depends_on = [
    kubectl_manifest.crdb_cluster,
    kubectl_manifest.database_secrets,
    kubectl_manifest.init_db_script,
  ]
}
