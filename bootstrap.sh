#!/usr/bin/env bash
set -euo pipefail

CLUSTER_NAME="kind-cluster-bootstrap"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG_FILE="${SCRIPT_DIR}/kind-config.yaml"
KUBECONFIG_PATH="${HOME}/.kube/${CLUSTER_NAME}-kubeconfig"

ARGOCD_VERSION="v3.4.5"
ARGOCD_HOST="argocd.localtest.me"

command -v kind >/dev/null 2>&1 || { echo "Error: 'kind' is not installed. Install it with 'brew install kind'." >&2; exit 1; }
command -v kubectl >/dev/null 2>&1 || { echo "Error: 'kubectl' is not installed. Install it with 'brew install kubectl'." >&2; exit 1; }

if kind get clusters 2>/dev/null | grep -qx "${CLUSTER_NAME}"; then
  echo "Cluster '${CLUSTER_NAME}' already exists. Skipping creation."
else
  echo "Creating Kind cluster '${CLUSTER_NAME}'..."
  kind create cluster --name "${CLUSTER_NAME}" --config "${CONFIG_FILE}"
fi

echo "Exporting kubeconfig to ${KUBECONFIG_PATH}..."
kind get kubeconfig --name "${CLUSTER_NAME}" > "${KUBECONFIG_PATH}"

export KUBECONFIG="${KUBECONFIG_PATH}"

echo "Installing ingress-nginx controller..."
kubectl apply -f https://raw.githubusercontent.com/kubernetes/ingress-nginx/main/deploy/static/provider/baremetal/deploy.yaml

echo "Waiting for ingress-nginx controller to be ready..."
kubectl wait --namespace ingress-nginx \
  --for=condition=ready pod \
  --selector=app.kubernetes.io/component=controller \
  --timeout=180s

echo "Pinning ingress-nginx controller Service to NodePort 30080/30443 to match kind-config.yaml's extraPortMappings..."
kubectl patch svc ingress-nginx-controller -n ingress-nginx --type=json -p \
  '[{"op":"replace","path":"/spec/type","value":"NodePort"},
    {"op":"replace","path":"/spec/ports/0/nodePort","value":30080},
    {"op":"replace","path":"/spec/ports/1/nodePort","value":30443}]'

echo "Installing ArgoCD ${ARGOCD_VERSION}..."
kubectl create namespace argocd --dry-run=client -o yaml | kubectl apply -f -
# Server-side apply is required: ArgoCD's applicationsets CRD is larger than the
# 256KB limit for the last-applied-configuration annotation that client-side
# apply relies on. --force-conflicts lets the bootstrap re-adopt fields on
# idempotent re-runs.
kubectl apply --server-side --force-conflicts -n argocd \
  -f "https://raw.githubusercontent.com/argoproj/argo-cd/${ARGOCD_VERSION}/manifests/install.yaml"

echo "Configuring argocd-server for insecure (plain-HTTP) mode so ingress-nginx can route to it..."
kubectl patch configmap argocd-cmd-params-cm -n argocd --type merge -p '{"data":{"server.insecure":"true"}}'
# The server picks up the flag on start, so restart it to apply the setting on
# both fresh installs and idempotent re-runs.
kubectl rollout restart deployment/argocd-server -n argocd

echo "Exposing ArgoCD UI via ingress at http://${ARGOCD_HOST}..."
kubectl apply -f "${SCRIPT_DIR}/argocd/ingress.yaml"

echo "Waiting for ArgoCD server to be ready..."
kubectl rollout status deployment/argocd-server -n argocd --timeout=300s

echo "Applying root app-of-apps seed (hands off to the homelab-platform repo)..."
kubectl apply -f "${SCRIPT_DIR}/argocd/root-app.yaml"

echo ""
echo "Cluster '${CLUSTER_NAME}' is ready."
echo "To use it in this shell, run:"
echo ""
echo "  export KUBECONFIG=${KUBECONFIG_PATH}"
echo ""
echo "Then verify with: kubectl get nodes"
echo ""
echo "ArgoCD UI:  http://${ARGOCD_HOST}"
echo "  Username: admin"
echo "  Password: kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d ; echo"
echo ""
echo "ArgoCD is now reconciling the homelab-platform repo. Watch it converge with:"
echo "  kubectl get applications -n argocd"
