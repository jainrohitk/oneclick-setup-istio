# OneClick Istio: install in 5–10 minutes, master in 6 months

> Most tutorials stop at the install. This repo takes you from a running mesh on your laptop to knowing how to
> operate one: upgrades, overhead, complexity, and when *not* to use a mesh.

[![Istio](https://img.shields.io/badge/Istio-1.32-466BB0?logo=istio&logoColor=white)](https://istio.io)
[![Modes](https://img.shields.io/badge/mode-sidecar%20%7C%20ambient-blue)](docs/architecture.md#2-sidecar-vs-ambient-data-plane)
[![Install](https://img.shields.io/badge/run%20on-kind%20%7C%20AKS%20%7C%20any%20cluster-success)](#step-0-pick-where-to-run-it)
[![Lint](https://github.com/jainrohitk/oneclick-setup-istio/actions/workflows/lint.yml/badge.svg)](.github/workflows/lint.yml)
[![Follow on LinkedIn](https://img.shields.io/badge/Follow-Rohit%20Kumar%20Jain-0A66C2?logo=linkedin&logoColor=white)](https://www.linkedin.com/in/jainrohitk/)

One command creates a cluster (a **free local kind cluster** or **AKS**) or uses your own, installs Istio
(**istioctl**, **Helm** or the **AKS managed add-on**, in **sidecar** or **ambient** mode),
deploys a 3-version demo app, and gives you **7 runnable demos** of what a service mesh actually buys you.

```mermaid
flowchart LR
    U([User]) --> GW
    subgraph mesh[Service mesh: mTLS everywhere]
        GW[Ingress Gateway] -->|30%| V1[nginx v1]
        GW -->|30%| V2[nginx v2]
        GW -->|40%| V3[nginx v3]
    end
    istiod[[istiod<br/>control plane]] -. config + certs .-> mesh
    mesh -. metrics .-> K[Prometheus / Kiali / Grafana]
```

## Why a service mesh?

| Without a mesh | With Istio |
|---|---|
| Each team implements retries, timeouts and TLS in its own language and library | Defined once in YAML and enforced by the platform for every service |
| Canary = juggling replica counts | Exact traffic % or header-based routing, changed in seconds |
| "Is traffic encrypted?" → it depends | mTLS everywhere with automatic certificate rotation |
| Network policies by IP | Zero-trust authorization by **workload identity** |
| Inconsistent metrics per service | Golden signals (rate, errors, latency) and a live service graph for free |

## Quick start: try it on your laptop in 3 commands

**You need:** [Docker](https://docs.docker.com/get-docker/) (give it 4 CPUs / 8 GB), [kind](https://kind.sigs.k8s.io/docs/user/quick-start/#installation)
and [kubectl](https://kubernetes.io/docs/tasks/tools/). That's it. `istioctl` is downloaded for you.
Windows: run from **WSL2** (or Git Bash).

```bash
git clone https://github.com/jainrohitk/oneclick-setup-istio && cd oneclick-setup-istio
./oneclick.sh kind ambient      # local cluster + Istio + Kiali + demo app (~5-10 min)
scripts/try.sh traffic 200      # see the 30/30/40 canary split
```

Open **http://localhost:8080** (refresh to see v1/v2/v3) and run `scripts/try.sh dashboard` to open Kiali
(Graph → namespace `demo` → *Versioned app graph*). When you are done: `install/cluster-kind.sh delete`.

## Step 0: pick where to run it

| Option | Command | Creates the cluster? | Cost | Best for |
|---|---|---|---|---|
| **Local (kind)** | `./oneclick.sh kind [sidecar\|ambient]` | ✅ 3-node cluster in Docker, gateway on `localhost:8080` | Free | Learning, demos, first try |
| **Azure (AKS)** | `./oneclick.sh aks` | ✅ resource group + 3-node AKS with the managed Istio add-on | Azure VM pricing; delete when done | Trying a managed mesh in the cloud |
| **Bring your own** | `./oneclick.sh <helm\|istioctl> [sidecar\|ambient]` | ❌ uses your current `kubectl` context | Yours | EKS, GKE, AKS, minikube, k3d… |

```mermaid
flowchart LR
    S([Start]) --> Q{Have a cluster?}
    Q -- "No, just trying" --> K["./oneclick.sh kind ambient"]
    Q -- "No, want Azure" --> A["./oneclick.sh aks"]
    Q -- Yes --> H["./oneclick.sh helm ambient"]
    K & A & H --> T["scripts/try.sh traffic<br/>features/apply.sh list"]
```

<details>
<summary><b>Local cluster (kind): what gets created</b></summary>

[install/cluster-kind.sh](install/cluster-kind.sh) creates a kind cluster named `istio-lab` with 1 control plane and
2 workers (ztunnel runs on each node, so you see the per-node data plane). Port `8080` on your machine is mapped to
the Istio gateway, so the app works at `http://localhost:8080` without a LoadBalancer or port-forward.

```bash
install/cluster-kind.sh create              # create only (Istio not installed)
INSTALLER=helm ./oneclick.sh kind ambient   # use Helm instead of istioctl
KIND_WORKERS=0 KIND_HTTP_PORT=9090 ./oneclick.sh kind   # smaller cluster, different port
install/cluster-kind.sh delete              # remove everything
```
</details>

<details>
<summary><b>Azure (AKS): what gets created</b></summary>

[install/aks.sh](install/aks.sh) needs the [Azure CLI](https://learn.microsoft.com/cli/azure/install-azure-cli) (`az login` first).
If the cluster does not exist it creates resource group `istio-lab-rg` and a 3-node AKS cluster `istio-lab` in `eastus`
with `--enable-asm`, enables the external ingress gateway, and fetches credentials. If the cluster exists, it only
enables the add-on. Change names, region or revision in [config.env](config.env).

```bash
az login
./oneclick.sh aks
# ...
install/uninstall.sh && az group delete -n istio-lab-rg --yes --no-wait   # stop all costs
```
</details>

<details>
<summary><b>Bring your own cluster</b></summary>

Any conformant cluster running Kubernetes **1.33–1.37** (Istio 1.32 support range). The scripts install into your
**current kubectl context**, so check it first with `kubectl config current-context`. You need `kubectl` and `curl`, plus `helm`
for the Helm path. Without a LoadBalancer (minikube, k3d, bare metal), port-forward the gateway as `deploy.sh` suggests.

```bash
./oneclick.sh helm ambient      # recommended for real clusters: Helm + ambient (no sidecars)
./oneclick.sh helm sidecar      # Helm + classic sidecars
./oneclick.sh istioctl          # quickest install
```
</details>

Override defaults (Istio version, namespaces, cluster names) in [config.env](config.env) or via environment variables,
e.g. `ISTIO_VERSION=1.31.4 ./oneclick.sh kind`.

| Sample app | Kiali traffic distribution |
|---|---|
| ![sample nginx app](images/nginx-app.jpg) | ![Kiali traffic distribution](images/traffic-distribution-kiali.jpg) |

## Hands-on demos

```bash
features/apply.sh list          # then: features/apply.sh <name>; reset with: features/apply.sh reset
```

| Demo | What you will see | Try it |
|---|---|---|
| [00 Weighted canary](features/README.md#00-baseline) | 30/30/40 split across 3 versions | `scripts/try.sh traffic` |
| [01 Header canary](features/README.md#01-header-canary) | Only `x-canary: true` reaches v3 | `scripts/try.sh header` |
| [02 Fault injection](features/README.md#02-fault-injection) | 2s delays and 503s without code changes | `scripts/try.sh latency` |
| [03 Timeouts & retries](features/README.md#03-timeouts-retries) | Explicit resilience policy in Envoy | `scripts/try.sh routes` |
| [04 Circuit breaker](features/README.md#04-circuit-breaker) | Load shedding with 503 `UO` | `scripts/try.sh load` |
| [05 Strict mTLS](features/README.md#05-mtls-strict) | Plain-text clients rejected | `scripts/try.sh from-legacy` |
| [06 Authorization](features/README.md#06-authorization) | Only the gateway may call the app | `scripts/try.sh from-mesh` |

## Learn more

| Guide | What is inside |
|---|---|
| [How Istio works](docs/architecture.md) | Control/data plane, **sidecar vs ambient**, life of a request, in simple diagrams |
| [Choosing an install method](docs/install-options.md) | istioctl vs Helm vs AKS add-on, with a decision flowchart |
| [Running Istio in production](docs/operations.md) | The right setup, **upgrade treadmill**, **overhead numbers**, **complexity**, prod checklist |
| [Troubleshooting](docs/troubleshooting.md) | Symptom → cause → fix, Envoy response flags |

## The honest trade-off (TL;DR of the [ops guide](docs/operations.md))

- **Maintenance:** a new minor release every ~3 months, each supported ~6 months. Plan **2+ upgrades a year** and use revision-based canary upgrades.
- **Overhead:** sidecars cost ~0.2 vCPU / 60 MB **per pod** at 1k rps. Ambient's ztunnel costs ~0.06 vCPU / 12 MB **per node**.
- **Complexity:** an extra network hop to debug, new CRDs to learn, and config that needs an owner.
- **Skip it if** you have a handful of services, no mTLS/zero-trust requirement, and no team to own the platform.

## Repo layout

```text
oneclick.sh            one command: (create cluster +) install + addons + demo app
config.env             pinned versions and names (override via env vars)
install/               cluster-kind.sh | istioctl.sh | helm.sh | aks.sh | addons.sh | uninstall.sh | lib.sh
app/                   demo image (Dockerfile, build.sh), k8s manifests, deploy.sh
features/              00-baseline … 06-authorization + apply.sh + README (playbook)
scripts/try.sh         traffic generator and verification helpers
docs/                  architecture, install options, operations, troubleshooting
```

## Cleanup

```bash
install/uninstall.sh            # removes app, addons and Istio; keeps the cluster
install/cluster-kind.sh delete  # local: deletes the whole kind cluster
az group delete -n istio-lab-rg --yes --no-wait   # AKS: deletes the cluster and stops all costs
```

> **Scope:** this is a learning lab. The sample observability addons are demo-grade (no auth, no persistence).
> See the [production checklist](docs/operations.md#6-production-readiness-checklist) before taking any of this further.

---

Maintained by **Rohit Kumar Jain**. Feedback and PRs welcome. If this helped you, a ⭐ helps others find it.

🔔 **[Follow me on LinkedIn](https://www.linkedin.com/in/jainrohitk/)** for practical, no-fluff content on Istio, Kubernetes and DevOps.
