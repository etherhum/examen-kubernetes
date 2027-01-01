# Droits du secrets engine Kubernetes de Vault sur le ServiceAccount todolist
resource "kubectl_manifest" "vault_token_creator" {
  for_each = toset(["token-creator-role.yaml", "token-creator-rolebinding.yaml"])

  yaml_body = file("${local.manifests}/vault/${each.value}")
}
