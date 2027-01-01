#!/usr/bin/env bash
# Génère de nouveaux mots de passe et les chiffre en SealedSecret.
# Les valeurs en clair restent en mémoire : elles ne sont ni affichées ni écrites.
# À lancer seulement pour changer les mots de passe ou la clé de chiffrement.
set -euo pipefail
cd "$(dirname "$0")/.."

CERT=manifests/sealed-secrets/public-cert.pem
DB_NAME=tpkubernetes
APP_USER=todolist
VAULT_USER=vault_admin

app_password="$(openssl rand -hex 24)"
vault_password="$(openssl rand -hex 24)"
grafana_password="$(openssl rand -hex 16)"

# seal <namespace> <nom> <fichier>, avec les lignes CLE=valeur sur l'entrée standard
seal() {
  mkdir -p "$(dirname "$3")"
  kubectl create secret generic "$2" -n "$1" --from-env-file=/dev/stdin --dry-run=client -o yaml |
    kubeseal --cert "$CERT" --format yaml >"$3"
  echo "chiffré : $3"
}

# Base de données (namespace db) : nom, utilisateur et mot de passe
seal db cockroachdb-app manifests/database/sealedsecret-app.yaml <<EOT
COCKROACH_DATABASE=$DB_NAME
COCKROACH_USER=$APP_USER
COCKROACH_PASSWORD=$app_password
EOT

# Compte utilisé par Vault pour créer les credentials dynamiques
seal db cockroachdb-vault manifests/database/sealedsecret-vault.yaml <<EOT
VAULT_DB_USER=$VAULT_USER
VAULT_DB_PASSWORD=$vault_password
EOT

# Mêmes identifiants applicatifs, côté backend (namespace todolist)
seal todolist backend-db manifests/backend/sealedsecret.yaml <<EOT
DB_USER=$APP_USER
DB_PASSWORD=$app_password
EOT

# Compte admin de Grafana
seal monitoring grafana-admin manifests/monitoring/sealedsecret-grafana.yaml <<EOT
admin-user=admin
admin-password=$grafana_password
EOT
