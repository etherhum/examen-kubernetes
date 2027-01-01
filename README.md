# Examen Kubernetes

Déploiement de l'application todolist (FastAPI, React, CockroachDB) sur Kubernetes, avec
Prometheus, Grafana, Vault, cert-manager et OpenSearch.

- **[Rapport](docs/RAPPORT.md)** : architecture, décisions, CRD, limites et captures d'écran
- [Sujet d'origine](SUJET.md)

## Démarrage

Il faut Docker (au moins 10 Go de mémoire), `minikube`, `kubectl`, `helm`, `terraform` ≥ 1.11, `jq` et `openssl`.

1. Placer la clé de déchiffrement fournie à part dans `secrets/sealed-secrets.key`.
2. Déployer, puis vérifier :

   ```bash
   make up
   make validate
   ```

3. Dans un autre terminal, ouvrir l'accès HTTPS, puis aller sur <https://app.localhost> :

   ```bash
   make tunnel
   ```

Sans la clé, `NEW_KEY=1 ./scripts/sealed-key.sh` puis `./scripts/seal-secrets.sh` créent une
nouvelle paire et de nouveaux mots de passe (`kubeseal` est alors nécessaire).

`make help` liste toutes les commandes. `make destroy` supprime le cluster.

## Accès aux interfaces

| Interface | Port-forward (`--context examen-k8s`) | Compte |
|---|---|---|
| Grafana | `-n monitoring svc/prometheus-grafana 3000:80` | `admin`, mot de passe dans le Secret `grafana-admin` |
| Prometheus | `-n monitoring svc/prometheus-kube-prometheus-prometheus 9090` | aucun |
| Vault | `-n vault svc/vault 8200` | token `root` (mode dev) |
| OpenSearch Dashboards | `-n logging svc/opensearch-dashboards 5601` | aucun |

```bash
kubectl --context examen-k8s get secret grafana-admin -n monitoring -o jsonpath='{.data.admin-password}' | base64 -d
```

## Organisation

| Dossier | Contenu |
|---|---|
| `manifests/` | Manifests Kubernetes et valeurs Helm, par composant |
| `terraform/01-platform` | Namespaces, opérateurs, charts Helm, base de données |
| `terraform/02-vault` | Configuration de Vault, avec le provider Vault |
| `terraform/03-app` | Application, certificats, Ingress, supervision |
| `scripts/` | Cluster, images, secrets, validation |
| `backend/`, `frontend/`, `resources/` | Fichiers fournis par le sujet, non modifiés |
