#!/usr/bin/env bash
# Applique une couche Terraform : scripts/terraform.sh <couche> [commande] [options]
set -euo pipefail
cd "$(dirname "$0")/../terraform/$1"
command="${2:-apply}"
shift; shift || true

[ -d .terraform ] || terraform init -input=false
case "$command" in
  apply | destroy) terraform "$command" -input=false -auto-approve "$@" ;;
  *) terraform "$command" "$@" ;;
esac
