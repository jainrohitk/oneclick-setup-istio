# Running Istio in production: setup, maintenance, overhead and complexity

Installing Istio takes 5–10 minutes. Mastering it takes about 6 months, roughly the lifetime of one Istio release.
This is the checklist I wish I had on day one.

## 1. Should you adopt a service mesh at all?

```mermaid
flowchart TD
    A{More than ~10 services talking<br/>to each other over HTTP/gRPC?} -- No --> N1[Probably not yet.<br/>Use Ingress + NetworkPolicies + app libraries]
    A -- Yes --> B{Need ANY of: mTLS everywhere, zero-trust authz,<br/>canary/traffic shifting, uniform golden metrics?}
    B -- No --> N2[Not yet. Revisit when compliance<br/>or reliability needs appear]
    B -- Yes --> C{Team can own a platform component<br/>with quarterly upgrades?}
    C -- No --> M[Use a managed mesh<br/>e.g. AKS Istio add-on]
    C -- Yes --> Y[Self-managed Istio<br/>start with ambient + Helm]
```

**Good reasons:** compliance-driven encryption in transit, zero-trust service identity, progressive delivery,
consistent telemetry across polyglot services, and resilience policies owned by the platform rather than every team.

**Bad reasons:** "everyone uses it", only needing an ingress controller, or a handful of services in a single language that already uses a resilience library.

## 2. Setting it up the right way

| Do | Avoid |
|---|---|
| **Pin versions** (`ISTIO_VERSION`) and store install values in Git (Helm values / IstioOperator overlay) | `curl \| sh` latest in CI; config that only lives in someone's terminal history |
| Install with **revisions** (`--set revision=1-32-0`) so upgrades can be canaried | In-place upgrades of a single unnamed control plane in production |
| Run **istiod ≥ 2 replicas** with a PodDisruptionBudget and HPA | A single istiod. New pods cannot get certs or config during an outage |
| Put **gateways in their own namespace**, managed by the platform team | Gateways in `istio-system` shared with the control plane |
| Name service ports (`http`, `grpc`, `tcp`) or set `appProtocol` | Relying on protocol sniffing |
| Roll out mTLS **PERMISSIVE → observe → STRICT**, one namespace at a time | Mesh-wide STRICT on day one (breaks non-mesh callers) |
| Use **`Sidecar` resources / `discoverySelectors`** to scope config at scale | Every proxy knowing every service in a 5,000-pod cluster (memory blowup) |
| Plug in your own CA (cert-manager / istio-csr, Key Vault) for production | Default self-signed root that expires and is not backed up |
| Gate changes with `istioctl analyze` in CI | Finding typos when traffic breaks |
| Replace sample addons with a hardened stack (managed Prometheus/Grafana, OTel) | Running `samples/addons` (no auth, no persistence) in production |

## 3. Maintenance: the upgrade treadmill

Istio ships a minor release **roughly every quarter**, and each minor is supported for about **6–7 months**
(until 6 weeks after N+2). Budget for **at least two upgrades per year**. Check the
[supported releases](https://istio.io/latest/docs/releases/supported-releases/) page and your Kubernetes version
compatibility before every upgrade.

### Canary (revision-based) upgrade

```mermaid
flowchart LR
    subgraph Before
        O[istiod 1-31] --> NS1[ns: payments<br/>rev=stable]
        O --> NS2[ns: orders<br/>rev=stable]
    end
    subgraph During
        O2[istiod 1-31<br/>tag: stable] --> NS3[payments]
        N2[istiod 1-32<br/>tag: canary] --> NS4[orders<br/>moved first]
    end
    subgraph After
        N3[istiod 1-32<br/>tag: stable] --> NS5[payments]
        N3 --> NS6[orders]
    end
    Before --> During --> After
```

1. Install the new control plane side by side: `helm install istiod-1-32 istio/istiod --set revision=1-32-0 ...`
2. Move one low-risk namespace to the new revision (with **revision tags** you just re-point the tag), then
   restart its pods (sidecar) or let ztunnel and waypoints follow (ambient).
3. Watch error rates and latency. Roll back by re-pointing the label or tag.
4. Move the remaining namespaces, then the gateways, then remove the old revision.

On **AKS**: `az aks mesh upgrade start --revision asm-X-Y` → relabel and restart namespaces → `az aks mesh upgrade complete`
(or `rollback`). Microsoft handles patch versions automatically; you own minor upgrades.

### Recurring operational tasks

| Task | Frequency | Command / tool |
|---|---|---|
| Patch upgrade (CVE fixes) | Monthly-ish | `helm upgrade` same minor / AKS auto-patches |
| Minor upgrade | Every 3–6 months | Revision canary (above) |
| Check config health | Every change (CI) | `istioctl analyze -A` |
| Check proxy sync / version skew | Weekly | `istioctl proxy-status` |
| Root CA rotation | Plan it on day one (self-signed root defaults to 10 years; workload certs rotate every 24h automatically) | cert-manager / istio-csr / plug-in CA |
| Review `AuthorizationPolicy` drift | Quarterly | GitOps diff, Kiali security view |
| Load-test circuit breaker limits | After capacity changes | fortio / k6 |

## 4. Overhead (what it really costs)

Numbers from the official [Istio performance benchmarks](https://istio.io/latest/docs/ops/deployment/performance-and-scalability/)
(1 KB HTTP payload, 1,000 rps, mTLS on). Your numbers will differ, so measure.

| Component | CPU | Memory | Scales with |
|---|---|---|---|
| Sidecar (Envoy) | ~0.20 vCPU | ~60 MB | **per pod** × config size |
| ztunnel (ambient) | ~0.06 vCPU | ~12 MB | **per node** |
| Waypoint (ambient L7) | ~0.25 vCPU | ~60 MB | per namespace/service that needs L7 |
| istiod | 0.5–2 vCPU | 1–4 GB | # proxies, config churn, # services |

**Back-of-the-envelope for 200 pods on 10 nodes** (default *requests*, i.e. capacity you reserve and pay for):
- Sidecar: 200 × (100m CPU, 128 Mi) ≈ **20 vCPU and 25 GiB reserved**, before any traffic.
- Ambient (L4 only): 10 ztunnels × (200m CPU, 512 Mi) ≈ **2 vCPU and 5 GiB**, plus waypoints only where you need L7.
- Tune requests to observed usage. Sidecar defaults are generous for idle pods and tight for busy ones.

**Latency:** each proxy hop adds sub-millisecond to low-millisecond P90 latency. Sidecar mode has 2 hops per call
(client + server), ambient L4 has 2 lightweight ztunnel hops, and ambient L7 adds 1 waypoint hop. Telemetry
(access logs, tracing) is the biggest tunable cost. Sample traces and avoid logging every request in production.

## 5. Complexity: be honest about it

| Area | What gets harder | How to contain it |
|---|---|---|
| **Debugging** | One more hop. "Is it my app or the mesh?" | `istioctl proxy-config`, `istioctl analyze`, Envoy response flags (`UO`, `UF`, `NR`) in access logs |
| **Startup ordering** (sidecar) | App starts before the proxy is ready; Jobs never finish | `holdApplicationUntilProxyStarts: true`, native sidecars (K8s ≥ 1.29), or ambient |
| **Upgrades** | Control plane, data plane and Kubernetes versions must stay compatible | Revisions + tags, GitOps, a staging cluster |
| **Config sprawl** | Hundreds of VirtualServices and policies across teams | Ownership by namespace, `exportTo`, admission policies, CI `istioctl analyze` |
| **Mental model** | New CRDs and concepts for every team | Platform team owns mesh config; app teams get golden paths and templates |
| **Security** | Misconfigured `AuthorizationPolicy` silently allows too much | Default-deny per namespace, `AUDIT`/dry-run first, policy tests |

> **The trade:** you move resilience, security and observability *out of every service* and *into one platform*.
> That platform needs an owner. Without one, a mesh adds risk instead of removing it.

## 6. Production-readiness checklist

- [ ] Versions pinned; install config in Git; upgrades rehearsed in staging
- [ ] Revision-based install with revision tags
- [ ] istiod HA (≥ 2 replicas, PDB, HPA); gateways HA with PDB and anti-affinity
- [ ] Custom root/intermediate CA, with rotation documented
- [ ] mTLS STRICT per namespace (after a PERMISSIVE observation period)
- [ ] Default-deny `AuthorizationPolicy` per namespace + explicit ALLOWs
- [ ] Resource requests/limits for proxies tuned (`sidecar.istio.io/proxyCPU` annotations / Helm values)
- [ ] `Sidecar` / `discoverySelectors` to limit config scope
- [ ] Production-grade telemetry (managed Prometheus, OTel tracing with sampling), not `samples/addons`
- [ ] Alerts on istiod push errors, 5xx by service, certificate expiry
- [ ] `istioctl analyze` in CI for every mesh config change
- [ ] Runbooks for "mesh vs app" triage
