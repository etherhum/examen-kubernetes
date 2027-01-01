# Journal d'audit sur la sortie standard : kubectl logs vault-0 -n vault
# Les valeurs sensibles y apparaissent sous forme de HMAC.
resource "vault_audit" "stdout" {
  type = "file"

  options = {
    file_path = "stdout"
  }
}
