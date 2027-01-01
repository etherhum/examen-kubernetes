#!/usr/bin/env bash
# Applique la couche 2 (configuration de Vault) à travers un port-forward temporaire.
set -euo pipefail
cd "$(dirname "$0")/.."

PORT="${VAULT_PORT:-18200}"
CONTEXT="${PROFILE:-examen-k8s}"
kc() { kubectl --context "$CONTEXT" "$@"; }

kc wait pod/vault-0 -n vault --for=condition=Ready --timeout=90s
# Appel direct de kubectl (pas via kc) pour que $! soit bien son PID
kubectl --context "$CONTEXT" port-forward -n vault svc/vault "$PORT:8200" >/dev/null 2>&1 &
forward=$!
trap 'kill "$forward" 2>/dev/null || true' EXIT

export VAULT_ADDR="http://127.0.0.1:$PORT"
export VAULT_TOKEN="${VAULT_TOKEN:-root}" # token fixe du mode dev
for _ in {1..30}; do
  curl -fs "$VAULT_ADDR/v1/sys/health" >/dev/null && break
  sleep 1
done

# Passés par l'environnement : rien n'est écrit sur disque
read_secret() { kc get secret "$1" -n db -o jsonpath="{.data.$2}" | base64 -d; }
TF_VAR_db_admin_password="$(read_secret cockroachdb-vault VAULT_DB_PASSWORD)"
TF_VAR_db_ca="$(read_secret cockroachdb-node 'ca\.crt')"
export TF_VAR_db_admin_password TF_VAR_db_ca

./scripts/terraform.sh 02-vault "$@"

# En mode dev, un redémarrage de Vault crée une nouvelle CA. Si le certificat en place
# ne vient plus d'elle, supprimer son Secret suffit : cert-manager le redemande.
pem="$(mktemp -d)"
trap 'kill "$forward" 2>/dev/null || true; rm -rf "$pem"' EXIT
if curl -fs "$VAULT_ADDR/v1/pki/ca/pem" -o "$pem/ca.pem" &&
  kc get secret app-localhost-tls -n todolist -o jsonpath='{.data.tls\.crt}' 2>/dev/null |
  base64 -d >"$pem/app.pem" && [ -s "$pem/app.pem" ] &&
  ! openssl verify -CAfile "$pem/ca.pem" "$pem/app.pem" >/dev/null 2>&1; then
  echo "CA de Vault renouvelée : nouveau certificat demandé."
  kc delete secret app-localhost-tls -n todolist
fi
