# Choosing how to install Istio

There is no single "best" installer, only the right one for your operating model.

```mermaid
flowchart TD
    Q1{On AKS and want Microsoft<br/>to run the control plane?}
    Q1 -- Yes --> AKS[AKS Istio add-on<br/>install/aks.sh]
    Q1 -- No --> Q2{Need ambient mode or the<br/>latest Istio release?}
    Q2 -- "Yes / don't care" --> Q3{Production, GitOps,<br/>many clusters?}
    Q3 -- Yes --> HELM[Helm<br/>install/helm.sh]
    Q3 -- "No, a lab or quick PoC" --> CTL[istioctl<br/>install/istioctl.sh]
    Q2 -- "Need OpenShift" --> SAIL[Sail Operator<br/>not covered here]
```

| | istioctl | Helm | AKS add-on (managed) |
|---|---|---|---|
| **Best for** | Labs, learning, fast PoCs | Production, GitOps (Argo CD / Flux) | AKS teams that want less to operate |
| **Who runs istiod** | You | You | Microsoft (SLA, patching) |
| **Version choice** | Any release | Any release | Microsoft-supported `asm-X-Y` revisions only (usually 1–2 minors behind upstream) |
| **Ambient mode** | ✅ | ✅ | ❌ sidecar only (managed ambient is in preview as [Azure Kubernetes Application Network](https://learn.microsoft.com/azure/application-network/traffic-management-use-cases)) |
| **Upgrade path** | `istioctl upgrade` or revisions | `helm upgrade` / revisions + tags (per-chart, controlled) | `az aks mesh upgrade start/complete` (canary, rollback built in) |
| **Customisation** | Full (IstioOperator overlay) | Full (values.yaml) | Limited ([allowed MeshConfig](https://learn.microsoft.com/azure/aks/istio-meshconfig) only) |
| **Drift / declarative** | Imperative CLI | Declarative, diffable | Declarative via ARM/Bicep/Terraform |
| **Observability** | Sample addons | Sample addons | Azure Monitor managed Prometheus + Managed Grafana |
| **Ops overhead** | Medium | Medium–High | **Low** |

### What changed since older tutorials

- The **in-cluster IstioOperator controller was removed** (1.24). `istioctl` still reads the `IstioOperator` *file format*,
  but there is no operator running in the cluster. Use Helm or the Sail Operator for a controller-driven install.
- **Ambient mode is GA** (1.24+) and is the direction most new installs take.
- Helm charts are the **recommended production installer** upstream.
- **Gateway API** is the long-term traffic API. Istio's classic `Gateway`/`VirtualService` APIs remain fully supported.

### What each script in this repo does

| Step | istioctl.sh | helm.sh | aks.sh |
|---|---|---|---|
| 1 | Download pinned `istioctl` (`ISTIO_VERSION`) | `helm repo add istio` | Create the cluster or enable the add-on |
| 2 | `istioctl x precheck` | `istio-base` (CRDs) | Enable external ingress gateway |
| 3 | `istioctl install` with overlay (`default` or `ambient` profile + gateway) | `istiod` (+ `istio-cni`, `ztunnel` in ambient) | Detect revision `asm-X-Y` |
| 4 | Wait for deployments | `istio-ingress` gateway chart | Record the `istio.io/rev` label |
| 5 | Write `.mesh.env` | Write `.mesh.env` | Write `.mesh.env` |

`.mesh.env` records the gateway namespace, selector and namespace label, so `app/deploy.sh`, `features/apply.sh`
and `install/uninstall.sh` work the same for every method. No YAML is rewritten in place.
