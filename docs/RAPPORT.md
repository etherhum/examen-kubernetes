# Rapport : examen Kubernetes

Toutes les phases du sujet sont déployées, avec les bonus : Terraform, Sealed Secrets,
CockroachDB, provider Vault, authentification Kubernetes de Vault et Vault PKI.
`make validate` contrôle 30 points de validation sur le cluster en marche.

## 1. Architecture

```mermaid
flowchart TB
  user([Navigateur]) -->|HTTPS app.localhost| ing[Ingress NGINX]

  subgraph todolist
    front[Frontend Nginx x2]
    back[Backend FastAPI x2]
  end
  subgraph db
    crdb[(CockroachDB x3)]
  end
  subgraph vault
    v[Vault : database, PKI, Kubernetes]
  end
  subgraph cert-manager
    cm[cert-manager]
  end
  subgraph monitoring
    prom[Prometheus] --> graf[Grafana]
  end
  subgraph logging
    fb[Fluent Bit] --> os[(OpenSearch)] --> osd[OpenSearch Dashboards]
  end

  ing -->|"/"| front
  ing -->|"/api"| back
  front -->|"/health, /ready, /version"| back
  back -->|SQL, TLS| crdb
  v -->|comptes temporaires| crdb
  cm -->|demande de signature| v
  cm -->|Secret TLS| ing
  prom -->|"/metrics"| back
  front -.logs.-> fb
  back -.logs.-> fb
```

Chaque composant a son namespace. Le déploiement se fait en trois couches Terraform, car
chacune a besoin de la précédente :

| Couche | Rôle | Pourquoi à part |
|---|---|---|
| `01-platform` | Opérateurs, charts Helm, base de données | Installe les CRD utilisées ensuite |
| `02-vault` | Moteurs, rôles et politiques de Vault | Vault et la base doivent déjà répondre |
| `03-app` | Application, certificats, Ingress, supervision | Le certificat est signé par Vault |

## 2. Décisions techniques

### Déploiement

- **Terraform applique les YAML de `manifests/`** au lieu de les réécrire en HCL. Les manifests
  restent lisibles et utilisables avec `kubectl`, et rien n'est écrit en double.
- **Versions figées** pour les images, les charts et les providers. Avec `latest`, Kubernetes
  tenterait de télécharger des images qui n'existent qu'en local.
- **Dossier `manifests/`** : le `.gitignore` du sujet exclut `kubernetes/`.

### Application

- **Deux probes, deux rôles.** `/health` échoue : le conteneur redémarre. `/ready` échoue (base
  coupée) : le pod sort du Service sans redémarrer, car un redémarrage ne réparerait rien.
- **`PGCONNECT_TIMEOUT=2`.** Sans délai maximal, une base injoignable bloquerait le backend,
  `/health` compris, et Kubernetes redémarrerait des pods sains.
- **Moindre privilège.** Le Role ne permet que de créer des pods. Le backend tourne sans root,
  avec un système de fichiers en lecture seule. Le frontend ne reçoit pas de jeton Kubernetes.

### Secrets

- **Sealed Secrets plutôt que SOPS.** Avec SOPS et Terraform, les valeurs déchiffrées finiraient
  dans le state. Ici, seul le contrôleur déchiffre, dans le cluster.
- **Clé fournie par le projet**, et non générée par le contrôleur : le dépôt reste déchiffrable sur
  un cluster neuf. La clé privée est transmise à part et n'est pas versionnée.
- **Aucun mot de passe dans le state Terraform** : celui de Vault passe par une variable éphémère
  et un argument en écriture seule (`password_wo`).

### Base de données : CockroachDB

CockroachDB a été préféré à PostgreSQL pour sa **tolérance aux pannes** : les données sont
répliquées sur 3 nœuds et le service continue si un pod tombe. Un PostgreSQL seul serait un point
de défaillance unique. Il parle le protocole PostgreSQL, donc l'application n'a pas changé.

En contrepartie, il consomme bien plus de mémoire. Pour une application aussi petite, PostgreSQL
suffirait ; le choix vise surtout à pratiquer un opérateur et une base distribuée.

- **v24.1**, car à partir de la v24.3 un cluster multi-nœuds sans licence est bridé après 7 jours.
- **TLS activé**, car l'authentification par mot de passe n'existe pas en mode non sécurisé.
- **Initialisation par un Job** qui exécute le script `init_db.py` du sujet, sans `kubectl cp` manuel.
- **Identifiants séquentiels** (`serial_normalization`). Par défaut, CockroachDB crée des
  identifiants sur 64 bits que JavaScript arrondit : le frontend viserait le mauvais item.

### Vault

- **Le compte de Vault n'est pas administrateur** : il crée des comptes et ne peut leur transmettre
  que la lecture.
- **Connexion des pods par ServiceAccount** : aucun token Vault n'est stocké. Le ServiceAccount
  `todolist` ne peut lire que `database/creds/ro`.
- **Moteur Kubernetes** : Vault émet des jetons de 10 minutes pour le seul ServiceAccount `todolist`.
- **Audit** activé sur la sortie standard : `kubectl logs vault-0 -n vault`.

Le backend garde un compte statique chiffré : le rôle demandé par le sujet est en lecture seule,
alors que l'application écrit en base.

### HTTPS

- **Certificat signé par la CA de Vault.** cert-manager s'y connecte avec un jeton court du
  ServiceAccount `vault-issuer`, qui peut seulement faire signer `app.localhost`.
- **L'Issuer auto-signé est conservé**, avec son propre certificat (`app-localhost-selfsigned`).

### Logs

- **Date ajoutée aux logs d'Uvicorn** par un fichier de configuration monté dans le pod. Sans elle,
  le parser du sujet ne reconnaît aucune ligne du backend.
- **Index pattern créé par un Job**, sans étape manuelle.

## 3. Corrections apportées au sujet

| Élément fourni | Problème constaté | Correction |
|---|---|---|
| Alerte `BackendNotReady` | Ne se déclenche jamais : les labels des deux côtés du `and` diffèrent | `and on (namespace, pod)` |
| Alerte `HighErrorRate` | Pourcentage multiplié deux fois par 100 dans le message | Calcul en ratio, seuil à 0,1 |
| PrometheusRule | Ignorée par Prometheus | Label `release: prometheus` |
| Révocation Vault | Échoue : les comptes expirés restent en base | Révoquer `SELECT` et les privilèges par défaut |
| Dashboard Grafana | Le filtre « Exclure /health et /ready » n'exclut pas `/metrics` | Espaces autour du `:` dans la variable |
| `values-opensearch.yaml` | Clés absentes du chart (`javaOpts`, `service.ports`) | Clés actuelles |
| `values-fluentbit.yaml` | `extraConfigMaps` n'existe pas ; `volumeMounts` retire la configuration | ConfigMap à part, montages du chart |

## 4. CRD utilisées

| CRD | Fournie par | Utilisation |
|---|---|---|
| `ServiceMonitor` | Prometheus Operator | Déclare `/metrics` du backend à Prometheus et ajoute `pod_name` et `namespace` |
| `PrometheusRule` | Prometheus Operator | Contient les 5 alertes du backend |
| `Prometheus`, `Alertmanager` | Prometheus Operator | Créées par le chart, décrivent les serveurs déployés |
| `Issuer` | cert-manager | Source des certificats : `selfsigned` et `vault-pki` |
| `Certificate` | cert-manager | Certificat voulu ; cert-manager crée et renouvelle le Secret TLS |
| `CertificateRequest` | cert-manager | Demande de signature, créée automatiquement |
| `SealedSecret` | Sealed Secrets | Secret chiffré, transformé en Secret dans le cluster |
| `CrdbCluster` | Opérateur CockroachDB | Décrit la base ; l'opérateur gère StatefulSet, PVC et certificats |

## 5. Tests réalisés

| Test | Résultat |
|---|---|
| Arrêt des 3 pods de la base | `/ready` à 503, `/health` à 200, aucun redémarrage du backend, données conservées |
| Arrêt prolongé de la base | Alerte `BackendNotReady` déclenchée |
| Backend à 0 réplica | Alerte `BackendDown` déclenchée |
| Erreurs répétées sur `/api/error` | Alerte `HighErrorRate` déclenchée |
| Redémarrage de Vault | `make vault` recrée la configuration et le certificat |
| Second `terraform plan` | Aucun changement sur les 3 couches |

Connexion avec un compte généré par Vault, depuis un pod `alpine/psql` :

```text
SELECT * FROM items;
 id |   title    |          created_at
----+------------+-------------------------------
  1 | Persistant | 2027-01-01 09:35:28.118549+00

INSERT INTO items (title) VALUES ('Test item');
ERROR:  user v-token-ro-dem85n2qlyot93lpxq6l-1798796686 does not have INSERT privilege on relation items
DELETE FROM items WHERE title = 'Test item';
ERROR:  user v-token-ro-dem85n2qlyot93lpxq6l-1798796686 does not have DELETE privilege on relation items
```

Certificat servi par l'Ingress :

```text
subject=CN=app.localhost
issuer=CN=Examen Kubernetes Root CA
X509v3 Subject Alternative Name: DNS:app.localhost
```

## 6. Limites

**Liées à Minikube**

- **Un seul nœud** : les 3 pods CockroachDB partagent la même machine. La panne d'un pod est
  couverte, pas celle du nœud.
- **Stockage `hostPath`** : les données disparaissent avec le cluster.
- **Pas de LoadBalancer réel** : `minikube tunnel` est nécessaire pour `https://app.localhost`.
- **Mémoire** : environ 7 Go utilisés, d'où un seul OpenSearch et un seul Prometheus.
- **Control plane non supervisé** : ses métriques ne sont pas exposées par Minikube.

**À changer pour la production**

- **Vault en mode dev** garde tout en mémoire, avec un token root connu. Il faudrait un stockage
  persistant, le déverrouillage automatique et TLS.
- **OpenSearch sans authentification**, comme dans les valeurs du sujet.
- **`/metrics` et `/api/env` sont publics** à travers l'Ingress : à restreindre.
- **Composants en fin de vie** : ingress-nginx n'est plus maintenu depuis mars 2026 (la suite est
  Gateway API) et la CRD `CrdbCluster` est annoncée comme dépréciée par CockroachDB.

## 7. Captures d'écran

### Application en HTTPS

![Application](captures/application-https.png)
![Création d'un pod de test](captures/application-pod-de-test.png)

### Prometheus et Grafana

![ServiceMonitor découvert](captures/prometheus-targets.png)
![Métriques du backend](captures/prometheus-metriques.png)
![Alertes](captures/prometheus-alertes.png)
![Dashboard Grafana](captures/grafana-dashboard.png)

### Vault

![Secrets engines](captures/vault-secrets-engines.png)
![Méthodes d'authentification](captures/vault-auth-methods.png)
![Rôle ro](captures/vault-database-role.png)
![Credentials dynamiques actifs](captures/vault-database-leases.png)
![Moteur Kubernetes](captures/vault-kubernetes-role.png)
![Certificats PKI](captures/vault-pki.png)

### OpenSearch Dashboards

![Logs du frontend et du backend](captures/opensearch-discover.png)
![Erreurs 500 du backend](captures/opensearch-backend.png)
