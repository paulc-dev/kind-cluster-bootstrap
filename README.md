# kind-cluster-bootstrap

Repeatable tooling for spinning up a local multi-node [Kind](https://kind.sigs.k8s.io/) (Kubernetes in Docker) cluster for development, using a 1 control-plane / 2 worker-node topology with an [ingress-nginx](https://kubernetes.github.io/ingress-nginx/) controller and [ArgoCD](https://argo-cd.readthedocs.io/) pre-installed and wired up to the host's HTTP/HTTPS ports.

ArgoCD makes this cluster the substrate for a GitOps workflow: the bootstrap script is the one imperative "seed" step (create the cluster, install ingress + ArgoCD), after which ArgoCD reconciles workloads from Git.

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
5. Install [ArgoCD](https://argo-cd.readthedocs.io/) (pinned version) into the `argocd` namespace via server-side apply, configure `argocd-server` for insecure (plain-HTTP) mode, and expose its UI through ingress-nginx at [`argocd.localtest.me`](http://argocd.localtest.me) (see [`argocd/ingress.yaml`](./argocd/ingress.yaml)).
6. Apply the root "app-of-apps" seed ([`argocd/root-app.yaml`](./argocd/root-app.yaml)), handing off to the [`homelab-platform`](https://github.com/paulc-dev/homelab-platform) repo — from here on, ArgoCD reconciles all workloads from Git (see [GitOps handoff](#gitops-handoff) below).
7. Print the `export KUBECONFIG=...` command to point `kubectl` at the new cluster, plus how to reach ArgoCD.

After running it, activate the context in your shell:

```bash
export KUBECONFIG=~/.kube/kind-cluster-bootstrap-kubeconfig
kubectl get nodes
kubectl get pods -n ingress-nginx
```

Any `Ingress` resource with `ingressClassName: nginx` deployed to this cluster will then be reachable at `http://<host>` (or `https://<host>` for TLS-terminated Ingresses) with no further setup — see [`k8s-podinfo`](../k8s-podinfo) for a worked example using `echo.localtest.me`.

## Accessing ArgoCD

Once the cluster is up, the ArgoCD UI is available at:

- **URL:** [http://argocd.localtest.me](http://argocd.localtest.me) (`*.localtest.me` resolves to `127.0.0.1`, routed through ingress-nginx)
- **Username:** `admin`
- **Password:** retrieve the auto-generated initial admin password with:

  ```bash
  kubectl -n argocd get secret argocd-initial-admin-secret \
    -o jsonpath='{.data.password}' | base64 -d ; echo
  ```

You can also log in with the ArgoCD CLI (`brew install argocd`):

```bash
argocd login argocd.localtest.me --insecure   # --insecure: server runs plain HTTP behind ingress
```

## GitOps handoff

This repo is the **imperative substrate**: `bootstrap.sh` is the one hand-run
step that creates the cluster, installs ingress + ArgoCD, and then applies a
single root "app-of-apps" ([`argocd/root-app.yaml`](./argocd/root-app.yaml)) —
the *seed*. That seed points at the [`homelab-platform`](https://github.com/paulc-dev/homelab-platform)
repo, which is the **declarative desired state**. Everything after the seed is
GitOps: ArgoCD reconciles the cluster to match `homelab-platform`, so workloads
change with a `git push`, not a `kubectl apply`.

```
bootstrap.sh (this repo)                 homelab-platform repo
  create cluster                           apps/
  install ingress + ArgoCD                   <child Application manifests>
  apply root-app.yaml  ────────seed───────►  ▲
                                             │ ArgoCD reconciles from Git
                                             └── watched continuously
```

Watch the reconciliation after bootstrap:

```bash
kubectl get applications -n argocd     # root + its children (e.g. k8s-podinfo)
```

## Tearing down the cluster

```bash
./cleanup.sh
```

This deletes the Kind cluster (which takes ingress-nginx and everything else deployed to it down with it) and removes its exported kubeconfig file.

## Repository layout

```
.
├── argocd/
│   ├── ingress.yaml    # Ingress exposing the ArgoCD UI via ingress-nginx
│   └── root-app.yaml   # Root app-of-apps seed → homelab-platform repo
├── bootstrap.sh        # Idempotent cluster + ingress + ArgoCD bootstrap script
├── cleanup.sh          # Cluster teardown script
├── kind-config.yaml    # Kind cluster topology definition
└── README.md
```
