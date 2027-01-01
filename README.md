# Examen Kubernetes

Déploiement de l'application todolist (FastAPI, React, CockroachDB) sur Kubernetes.
Le sujet d'origine est dans [SUJET.md](SUJET.md).

## Organisation

| Dossier | Contenu |
|---|---|
| `backend/`, `frontend/`, `resources/` | Code et fichiers fournis par le sujet |
| `manifests/` | Manifests Kubernetes et valeurs Helm, par composant |
| `terraform/` | Déploiement des manifests et des charts, en 3 couches |
| `scripts/` | Cluster, images, secrets, validation |

Commandes disponibles : `make help`.
