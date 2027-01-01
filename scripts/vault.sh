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

./scripts/terraform.sh 02-vault "$@"
