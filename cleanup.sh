#!/usr/bin/env bash
set -euo pipefail

CLUSTER_NAME="kind-cluster-bootstrap"
KUBECONFIG_PATH="${HOME}/.kube/${CLUSTER_NAME}-kubeconfig"

command -v kind >/dev/null 2>&1 || { echo "Error: 'kind' is not installed." >&2; exit 1; }

if kind get clusters 2>/dev/null | grep -qx "${CLUSTER_NAME}"; then
  echo "Deleting Kind cluster '${CLUSTER_NAME}'..."
  kind delete cluster --name "${CLUSTER_NAME}"
else
  echo "Cluster '${CLUSTER_NAME}' does not exist. Nothing to delete."
fi

if [ -f "${KUBECONFIG_PATH}" ]; then
  echo "Removing kubeconfig file at ${KUBECONFIG_PATH}..."
  rm -f "${KUBECONFIG_PATH}"
fi

echo "Cleanup complete."
