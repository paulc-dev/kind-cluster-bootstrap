#!/usr/bin/env bash
set -euo pipefail

CLUSTER_NAME="kind-cluster-bootstrap"
CONFIG_FILE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/kind-config.yaml"
KUBECONFIG_PATH="${HOME}/.kube/${CLUSTER_NAME}-kubeconfig"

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

echo ""
echo "Cluster '${CLUSTER_NAME}' is ready."
echo "To use it in this shell, run:"
echo ""
echo "  export KUBECONFIG=${KUBECONFIG_PATH}"
echo ""
echo "Then verify with: kubectl get nodes"
