variable "db_admin_user" {
  description = "Compte CockroachDB utilisé par Vault."
  type        = string
  default     = "vault_admin"
}

# Variable éphémère : ni le plan ni le state ne contiennent le mot de passe.
variable "db_admin_password" {
  description = "Mot de passe de ce compte, lu dans le cluster par scripts/vault.sh."
  type        = string
  sensitive   = true
  ephemeral   = true
}

variable "db_ca" {
  description = "Certificat de l'autorité de CockroachDB (public)."
  type        = string
}

resource "vault_mount" "database" {
  path        = "database"
  type        = "database"
  description = "Credentials dynamiques CockroachDB"
}

# CockroachDB parle le protocole PostgreSQL : le plugin postgresql convient.
resource "vault_database_secret_backend_connection" "cockroachdb" {
  backend       = vault_mount.database.path
  name          = "cockroachdb"
  allowed_roles = ["ro"]

  # Ne crée la connexion que si Vault arrive à s'authentifier. Le mot de passe de ce
  # compte n'est pas renouvelé par Vault, comme demandé (pas de rotate-root).
  verify_connection = true

  postgresql {
    connection_url      = "postgresql://{{username}}:{{password}}@cockroachdb-public.db.svc.cluster.local:26257/tpkubernetes?sslmode=verify-full"
    username            = var.db_admin_user
    password_wo         = var.db_admin_password
    password_wo_version = 1
    tls_ca              = var.db_ca
  }
}

resource "vault_database_secret_backend_role" "ro" {
  backend     = vault_mount.database.path
  name        = "ro"
  db_name     = vault_database_secret_backend_connection.cockroachdb.name
  default_ttl = 3600
  max_ttl     = 86400

  creation_statements = [
    "CREATE ROLE \"{{name}}\" WITH LOGIN PASSWORD '{{password}}' VALID UNTIL '{{expiration}}';",
    "GRANT CONNECT ON DATABASE tpkubernetes TO \"{{name}}\";",
    "GRANT USAGE ON SCHEMA public TO \"{{name}}\";",
    "GRANT SELECT ON ALL TABLES IN SCHEMA public TO \"{{name}}\";",
    "ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT SELECT ON TABLES TO \"{{name}}\";",
  ]

  # Deux écarts avec le SQL du sujet, sans lesquels les comptes expirés ne sont jamais
  # supprimés : révoquer SELECT (le seul droit accordé) plutôt que ALL, et annuler les
  # privilèges par défaut, qui empêchent sinon DROP ROLE.
  revocation_statements = [
    "ALTER DEFAULT PRIVILEGES IN SCHEMA public REVOKE SELECT ON TABLES FROM \"{{name}}\";",
    "REVOKE SELECT ON ALL TABLES IN SCHEMA public FROM \"{{name}}\";",
    "REVOKE USAGE ON SCHEMA public FROM \"{{name}}\";",
    "REVOKE CONNECT ON DATABASE tpkubernetes FROM \"{{name}}\";",
    "DROP ROLE IF EXISTS \"{{name}}\";",
  ]

  rollback_statements = [
    "DROP ROLE IF EXISTS \"{{name}}\";",
  ]
}
