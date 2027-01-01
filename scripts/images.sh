#!/usr/bin/env bash
# Construit les images et les charge dans Minikube (option A du sujet).
# Version fixe plutôt que "latest" : avec "latest", imagePullPolicy vaut Always
# et Kubernetes tenterait de télécharger une image qui n'existe qu'en local.
set -euo pipefail
cd "$(dirname "$0")/.."

PROFILE="${PROFILE:-examen-k8s}"
VERSION="${VERSION:-1.0.0}"

docker build -t "exam-kubernetes-backend:$VERSION" ./backend &
pid_backend=$!
docker build -t "exam-kubernetes-frontend:$VERSION" --build-arg VITE_API_BASE_URL="" ./frontend &
pid_frontend=$!
wait "$pid_backend"
wait "$pid_frontend"

minikube --profile "$PROFILE" image load "exam-kubernetes-backend:$VERSION"
minikube --profile "$PROFILE" image load "exam-kubernetes-frontend:$VERSION"
minikube --profile "$PROFILE" image ls | grep exam-kubernetes
