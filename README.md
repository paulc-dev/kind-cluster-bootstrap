# kind-cluster-bootstrap

Repeatable tooling for spinning up a local multi-node [Kind](https://kind.sigs.k8s.io/) (Kubernetes in Docker) cluster for development, using a 1 control-plane / 2 worker-node topology with HTTP/HTTPS ports mapped for a future ingress controller.

## Prerequisites

Install the required tooling via [Homebrew](https://brew.sh/):

```bash
brew install --cask docker        # or use Colima as a Docker Desktop alternative
brew install kind
brew install kubectl
```

Verify your tooling is ready:

```bash
docker info
kind version
kubectl version --client
```

## Cluster topology

Defined in [`kind-config.yaml`](./kind-config.yaml):

- 1x control-plane node
- 2x worker nodes
- Port mappings on the control-plane node:
  - Host `80` -> Node `30080` (HTTP)
  - Host `443` -> Node `30443` (HTTPS)

These mappings let you expose an ingress controller (e.g. ingress-nginx) via a `NodePort` service on `30080`/`30443` and reach it through `localhost` on standard ports.

## Spinning up the cluster

```bash
./bootstrap.sh
```

This script is idempotent — it will:

1. Check if the `kind-cluster-bootstrap` cluster already exists, and create it only if it doesn't.
2. Export a dedicated kubeconfig to `~/.kube/kind-cluster-bootstrap-kubeconfig`.
3. Print the `export KUBECONFIG=...` command to point `kubectl` at the new cluster.

After running it, activate the context in your shell:

```bash
export KUBECONFIG=~/.kube/kind-cluster-bootstrap-kubeconfig
kubectl get nodes
```

## Tearing down the cluster

```bash
./cleanup.sh
```

This deletes the Kind cluster and removes its exported kubeconfig file.

## Repository layout

```
.
├── bootstrap.sh       # Idempotent cluster creation script
├── cleanup.sh          # Cluster teardown script
├── kind-config.yaml    # Kind cluster topology definition
└── README.md
```
