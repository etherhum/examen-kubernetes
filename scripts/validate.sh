#!/usr/bin/env bash
# Vérifie les points de validation du sujet sur le cluster en marche.
# Les blocs sont indépendants et lancés en parallèle ; code retour 1 au moindre échec.
set -uo pipefail
cd "$(dirname "$0")/.."

CONTEXT="${PROFILE:-examen-k8s}"
WORK="$(mktemp -d)"
declare -a FORWARDS=()
trap 'kill "${FORWARDS[@]}" 2>/dev/null; rm -rf "$WORK"' EXIT

k() { kubectl --context "$CONTEXT" "$@"; }
vault() { k exec -n vault vault-0 -- env VAULT_ADDR=http://127.0.0.1:8200 VAULT_TOKEN="${TOKEN:-root}" vault "$@"; }

# check <description> <commande...> : réussi si la commande renvoie 0
check() {
  local name="$1"
  shift
  if "$@" >/dev/null 2>&1; then echo "  OK     $name"; else echo "  ECHEC  $name"; fi
}
# equals <description> <attendu> <obtenu>
equals() {
  if [ "$2" = "$3" ]; then echo "  OK     $1"; else echo "  ECHEC  $1 (attendu : $2, obtenu : $3)"; fi
}
# eventually <description> <attendu> <fonction> : réessaie pendant 90 s au plus
eventually() {
  local value
  for _ in {1..30}; do
    value="$("$3")"
    [ "$value" = "$2" ] && break
    sleep 3
  done
  equals "$1" "$2" "$value"
}
forward() {
  kubectl --context "$CONTEXT" port-forward -n "$1" "$2" "$3" >/dev/null 2>&1 &
  FORWARDS+=($!)
  disown # évite les messages "Terminated" à l'arrêt
}
code() { curl -sk -m 10 -o /dev/null -w '%{http_code}' "$@"; }

APP=https://app.localhost:28443
PROM=http://localhost:28090
OS=http://localhost:28200
OSD=http://localhost:28601
GRAFANA=http://localhost:28300
forward ingress-nginx svc/ingress-nginx-controller 28443:443
forward monitoring svc/prometheus-kube-prometheus-prometheus 28090:9090
forward monitoring svc/prometheus-grafana 28300:80
forward logging svc/opensearch-cluster-master 28200:9200
forward logging svc/opensearch-dashboards 28601:5601
for port in 28443 28090 28300 28200 28601; do
  for _ in {1..20}; do nc -z localhost "$port" 2>/dev/null && break; sleep 0.5; done
done

core() {
  echo "Phase 1 - Kubernetes Core"
  for d in backend frontend; do
    check "Deployment $d disponible" k wait "deploy/$d" -n todolist --for=condition=Available --timeout=20s
  done
  equals "Frontend servi" 200 "$(code $APP/)"
  equals "/ready avec la base disponible" 200 "$(code $APP/ready)"
  local id
  id="$(curl -sk -XPOST $APP/api/items -H 'Content-Type: application/json' -d '{"title":"validation"}' | jq -r .id)"
  equals "Modification d'un item" 200 "$(code -XPUT "$APP/api/items/$id" -H 'Content-Type: application/json' -d '{"title":"ok"}')"
  equals "Suppression d'un item" 204 "$(code -XDELETE "$APP/api/items/$id")"
  local pod
  pod="$(curl -sk -XPOST $APP/api/test-pod | jq -r .pod_name)"
  check "Pod de test créé par le backend (RBAC)" k get pod "$pod" -n todolist
  k delete pod "$pod" -n todolist --wait=false >/dev/null 2>&1
  equals "Le ServiceAccount ne peut pas supprimer de pods" no \
    "$(k auth can-i delete pods -n todolist --as system:serviceaccount:todolist:todolist 2>/dev/null)"
  equals "Aucun Secret en clair dans manifests/" "" "$(grep -rlE '^kind: Secret$' manifests)"
  equals "SealedSecrets déchiffrés" 4 \
    "$(k get sealedsecrets -A -o json | jq '[.items[]|select(any(.status.conditions[]?;.type=="Synced" and .status=="True"))]|length')"
  equals "Nœuds CockroachDB prêts" 3 "$(k get sts cockroachdb -n db -o jsonpath='{.status.readyReplicas}')"
  equals "PVC de la base liés" 3 "$(k get pvc -n db -o json | jq '[.items[]|select(.status.phase=="Bound")]|length')"
}

scraped_pods() {
  curl -s "$PROM/api/v1/query" --data-urlencode \
    'query=count(up{namespace="todolist",service="backend",pod_name!=""} == 1)' |
    jq -r '.data.result[0].value[1]'
}
loaded_alerts() {
  curl -s "$PROM/api/v1/rules" |
    jq '[.data.groups[]|select(.name=="backend.rules").rules[]|select(.health=="ok")]|length'
}

monitoring() {
  echo "Phase 2 - Observabilité"
  # Juste après un déploiement, Prometheus met jusqu'à une minute à charger sa configuration
  eventually "Pods backend scrapés par Prometheus" 2 scraped_pods
  eventually "Alertes chargées" 5 loaded_alerts
  local password
  password="$(k get secret grafana-admin -n monitoring -o jsonpath='{.data.admin-password}' | base64 -d)"
  equals "Dashboard présent dans Grafana" "Exam Kubernetes - Backend Metrics" \
    "$(curl -s -u "admin:$password" "$GRAFANA/api/dashboards/uid/exam-kubernetes" | jq -r .dashboard.title)"
}

vault_checks() {
  echo "Phase 3 - Vault"
  local jwt creds user password lease output
  jwt="$(k create token todolist -n todolist)"
  TOKEN="$(vault write -field=token auth/kubernetes/login role=todolist jwt="$jwt" 2>/dev/null)"
  check "Connexion par ServiceAccount (auth Kubernetes)" test -n "$TOKEN"
  creds="$(vault read -format=json database/creds/ro 2>/dev/null)"
  TOKEN=root
  user="$(jq -r .data.username <<<"$creds")"
  password="$(jq -r .data.password <<<"$creds")"
  lease="$(jq -r .lease_id <<<"$creds")"
  check "Credentials dynamiques générés" test -n "$user"
  output="$(printf '%s\n' "SELECT 'lecture-ok' FROM items LIMIT 1;" "INSERT INTO items (title) VALUES ('x');" "DELETE FROM items;" |
    k run "psql-check-$RANDOM" -n db --image=alpine/psql --rm -i --restart=Never --quiet \
      --env="PGPASSWORD=$password" -- -h cockroachdb-public -p 26257 -U "$user" -d tpkubernetes 2>&1)"
  check "Lecture autorisée" grep -qE 'lecture-ok|0 rows' <<<"$output"
  check "INSERT refusé" grep -q 'does not have INSERT privilege' <<<"$output"
  check "DELETE refusé" grep -q 'does not have DELETE privilege' <<<"$output"
  check "Révocation du compte temporaire" vault lease revoke -sync "$lease"
  check "Jeton Kubernetes temporaire émis" vault write kubernetes/creds/pod-creator kubernetes_namespace=todolist
}

tls() {
  echo "Phase 4 - Ingress et HTTPS"
  check "Issuers et Certificates prêts" k wait issuer,certificate --all -n todolist --for=condition=Ready --timeout=20s
  check "Secret TLS app-localhost-tls" k get secret app-localhost-tls -n todolist
  vault read -field=certificate pki/cert/ca >"$WORK/ca.pem" 2>/dev/null
  check "HTTPS vérifié avec la CA de Vault" curl -fs -m 10 --cacert "$WORK/ca.pem" "$APP/"
  equals "/api routé vers le backend" application/json "$(curl -sk -o /dev/null -w '%{content_type}' $APP/api/items)"
}

logs() {
  echo "Phase 5 - Logs"
  check "Fluent Bit sur tous les nœuds" k rollout status ds/fluent-bit -n logging --timeout=20s
  local app count
  for app in backend frontend; do
    # "status" n'existe que si le parser a reconnu la ligne
    count="$(curl -s "$OS/todolist-*/_count" -H 'Content-Type: application/json' -d "{\"query\":{\"bool\":{\"filter\":[
      {\"term\":{\"kubernetes.container_name.keyword\":\"$app\"}},
      {\"term\":{\"kubernetes.namespace_name.keyword\":\"todolist\"}},
      {\"exists\":{\"field\":\"status\"}},
      {\"range\":{\"@timestamp\":{\"gte\":\"now-5m\"}}}]}}}" | jq -r '.count // 0')"
    check "Logs récents du $app indexés et découpés" test "$count" -gt 0
  done
  equals "Index pattern" 'todolist*' \
    "$(curl -s "$OSD/api/saved_objects/index-pattern/todolist" | jq -r .attributes.title)"
}

blocks=(core monitoring vault_checks tls logs)
pids=()
for block in "${blocks[@]}"; do
  "$block" >"$WORK/$block" &
  pids+=($!)
done
wait "${pids[@]}"
for block in "${blocks[@]}"; do cat "$WORK/$block"; done

failures="$(cat "${blocks[@]/#/$WORK/}" | grep -c ECHEC)"
echo
if [ "$failures" -eq 0 ]; then echo "Tout est validé."; else echo "$failures point(s) en échec."; exit 1; fi
