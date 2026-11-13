#!/usr/bin/env bash
# Crea un clúster kind, construye las imágenes de Andes Market, las carga en el clúster y aplica los
# manifiestos de deploy/k8s (con sus fallas) adaptados por deploy/kind.
# Uso (desde la raíz del repo): deploy/kind/desplegar.sh        · Web: kubectl -n andes-market port-forward svc/web 8080:8080
# (c) Alejandro Fuentes de la Hoz · Curso DevSecOps UCV 2026
set -euo pipefail
cd "$(dirname "$0")/../.."
CLUSTER="${CLUSTER:-andes-lab}"
KIND_VERSION="${KIND_VERSION:-v0.32.0}"
KUBECTL_VERSION="${KUBECTL_VERSION:-v1.34.1}"
BIN="$HOME/.local/bin"; mkdir -p "$BIN"; export PATH="$BIN:$PATH"

command -v kind >/dev/null || { curl -fsSL -o "$BIN/kind" "https://kind.sigs.k8s.io/dl/${KIND_VERSION}/kind-linux-amd64"; chmod +x "$BIN/kind"; }
command -v kubectl >/dev/null || { curl -fsSL -o "$BIN/kubectl" "https://dl.k8s.io/release/${KUBECTL_VERSION}/bin/linux/amd64/kubectl"; chmod +x "$BIN/kubectl"; }

kind get clusters 2>/dev/null | grep -qx "$CLUSTER" || kind create cluster --name "$CLUSTER" --wait 120s

# Agente en un contenedor (lab/agente-docker): el API server de kind queda en 127.0.0.1 del equipo, que el
# contenedor no ve. Se conecta el agente a la red «kind» y se usa la dirección interna del clúster.
if [ -n "${AGENTE_CONTENEDOR:-}" ]; then
  docker network connect kind "$AGENTE_CONTENEDOR" 2>/dev/null || true
  kind export kubeconfig --name "$CLUSTER" --internal
fi

docker compose -p andes build
for svc in web gateway identity catalog orders payments documents notifications; do
  docker tag "andes-$svc" "andes-$svc:kind"
  kind load docker-image "andes-$svc:kind" --name "$CLUSTER"
done

cp db/init.sql deploy/kind/init.sql
kubectl kustomize --load-restrictor LoadRestrictionsNone deploy/kind | kubectl apply -f -
rm -f deploy/kind/init.sql

kubectl -n andes-market wait --for=condition=complete job/carga-inicial-bd --timeout=600s || true
kubectl -n andes-market rollout status deploy/web --timeout=300s || true
kubectl -n andes-market get pods -o wide
echo "Listo. Para abrir la tienda: kubectl -n andes-market port-forward svc/web 8080:8080"
