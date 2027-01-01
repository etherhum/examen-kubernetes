#!/usr/bin/env bash
# Installe dans le cluster la clé de déchiffrement Sealed Secrets du projet.
# - Clé présente dans secrets/ : elle est réutilisée (cas du correcteur).
# - Clé absente : une nouvelle paire est créée. Il faut alors relancer
#   scripts/seal-secrets.sh, car les secrets du dépôt ne seront plus lisibles.
# La clé est fournie avant le contrôleur, pour que les secrets versionnés
# restent déchiffrables sur un cluster recréé de zéro.
set -euo pipefail
cd "$(dirname "$0")/.."

CONTEXT="${PROFILE:-examen-k8s}"
KEY=secrets/sealed-secrets.key
CERT=manifests/sealed-secrets/public-cert.pem

if [ ! -f "$KEY" ]; then
  if [ -f "$CERT" ] && [ "${NEW_KEY:-}" != "1" ]; then
    echo "Clé privée absente : placer la clé fournie dans $KEY," >&2
    echo "ou relancer avec NEW_KEY=1 pour en créer une nouvelle." >&2
    exit 1
  fi
  mkdir -p secrets "$(dirname "$CERT")"
  (umask 077 && openssl req -x509 -nodes -newkey rsa:4096 -days 3650 \
    -subj "/CN=sealed-secrets/O=examen-kubernetes" \
    -keyout "$KEY" -out "$CERT" 2>/dev/null)
  chmod 644 "$CERT"
  echo "Nouvelle paire de clés créée."
fi

kc() { kubectl --context "$CONTEXT" "$@"; }
kc create namespace sealed-secrets --dry-run=client -o yaml | kc apply --server-side --field-manager=sealed-key -f - >/dev/null
kc create secret tls examen-sealing-key -n sealed-secrets --cert "$CERT" --key "$KEY" \
  --dry-run=client -o yaml |
  kubectl label --local -f - -o yaml sealedsecrets.bitnami.com/sealed-secrets-key=active |
  kc apply --server-side --field-manager=sealed-key -f -
