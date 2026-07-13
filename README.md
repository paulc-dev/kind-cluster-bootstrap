# kind-cluster-bootstrap

Repeatable tooling for spinning up a local multi-node [Kind](https://kind.sigs.k8s.io/) (Kubernetes in Docker) cluster for development, using a 1 control-plane / 2 worker-node topology with an [ingress-nginx](https://kubernetes.github.io/ingress-nginx/) controller pre-installed and wired up to the host's HTTP/HTTPS ports.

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

These mappings let an ingress controller reach `localhost` on standard ports via a `NodePort` service pinned to `30080`/`30443`.

## Spinning up the cluster

```bash
./bootstrap.sh
```

This script is idempotent — it will:

1. Check if the `kind-cluster-bootstrap` cluster already exists, and create it only if it doesn't.
2. Export a dedicated kubeconfig to `~/.kube/kind-cluster-bootstrap-kubeconfig`.
3. Install the [ingress-nginx](https://kubernetes.github.io/ingress-nginx/) controller (generic/baremetal manifest — *not* Kind's `hostPort`-based variant, since it doesn't fit this cluster's `NodePort`-based port mapping) and wait for it to become ready.
4. Patch the `ingress-nginx-controller` Service to `type: NodePort` with `nodePort: 30080`/`30443`, matching the `extraPortMappings` in `kind-config.yaml` so `http(s)://localhost` reaches it directly.
5. Print the `export KUBECONFIG=...` command to point `kubectl` at the new cluster.

After running it, activate the context in your shell:

```bash
export KUBECONFIG=~/.kube/kind-cluster-bootstrap-kubeconfig
kubectl get nodes
kubectl get pods -n ingress-nginx
```

Any `Ingress` resource with `ingressClassName: nginx` deployed to this cluster will then be reachable at `http://<host>` (or `https://<host>` for TLS-terminated Ingresses) with no further setup — see [`k8s-podinfo`](../k8s-podinfo) for a worked example using `echo.localtest.me`.

## Tearing down the cluster

```bash
./cleanup.sh
```

This deletes the Kind cluster (which takes ingress-nginx and everything else deployed to it down with it) and removes its exported kubeconfig file.

## Repository layout

```
.
├── bootstrap.sh       # Idempotent cluster creation script
├── cleanup.sh          # Cluster teardown script
├── kind-config.yaml    # Kind cluster topology definition
└── README.md
```
