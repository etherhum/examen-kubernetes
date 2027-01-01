#!/usr/bin/env bash
# Crée (ou redémarre) le cluster Minikube dédié à l'examen.
# Le contexte kubectl courant de la machine n'est pas modifié (--keep-context).
set -euo pipefail

PROFILE="${PROFILE:-examen-k8s}"

minikube start \
  --profile "$PROFILE" \
  --keep-context \
  --driver docker \
  --container-runtime containerd \
  --kubernetes-version "${K8S_VERSION:-v1.37.0}" \
  --cpus "${CPUS:-8}" \
  --memory "${MEMORY:-9500}" \
  --disk-size 40g
