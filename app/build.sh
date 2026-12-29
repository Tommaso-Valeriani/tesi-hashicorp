#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
IMAGE=${IMAGE:?indica utente/nome-immagine}
TAG=${TAG:-1.0}
docker build -t "$IMAGE:$TAG" .
docker push "$IMAGE:$TAG"
