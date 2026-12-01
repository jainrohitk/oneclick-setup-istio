# How Istio works (in 3 diagrams)

## 1. The big picture

Istio splits into a **control plane** (decides) and a **data plane** (does).

```mermaid
flowchart TB
    subgraph CP[Control plane]
        istiod[istiod<br/>config + certificates + service discovery]
    end
    subgraph DP[Data plane]
        GW[Ingress Gateway<br/>Envoy]
        P1[Proxy] --- A1[App A]
        P2[Proxy] --- A2[App B]
    end
    You([You: kubectl apply<br/>VirtualService, PeerAuthentication...]) --> K8s[(Kubernetes API)]
    K8s --> istiod
    istiod -- xDS config --> GW & P1 & P2
    istiod -- mTLS certs --> P1 & P2
    User([User]) --> GW --> P1 -->|mTLS| P2
```

- **istiod** watches Kubernetes, turns your YAML into Envoy config (xDS) and issues short-lived workload certificates (SPIFFE identities).
- **Proxies** do the actual work on every request: routing, retries, mTLS, metrics, and policy checks.
- **Your app does not change.** No SDK and no library, in any language.

## 2. Sidecar vs ambient data plane

**Sidecar mode:** an Envoy proxy runs inside every pod.

```mermaid
flowchart LR
    A[App A] --> EA[Envoy sidecar<br/>in pod A] -- "mTLS + L7" --> EB[Envoy sidecar<br/>in pod B] --> B[App B]
```

**Ambient mode:** a shared ztunnel per node handles L4 and mTLS. Add a waypoint only where you need L7.

```mermaid
flowchart LR
    A[App A] --> ZA[ztunnel<br/>node 1] -- "HBONE mTLS" --> W[waypoint<br/>optional, L7] --> ZB[ztunnel<br/>node 2] --> B[App B]
```

| | Sidecar | Ambient |
|---|---|---|
| Proxy location | One Envoy **per pod** | One **ztunnel per node** (L4) + optional **waypoint** per namespace/service (L7) |
| Onboarding | Label namespace + **restart pods** | Label namespace, **no restart** |
| L4 (mTLS, identity, L4 authz, TCP metrics) | ✅ | ✅ ztunnel |
| L7 (HTTP routing, retries, faults, L7 authz) | ✅ always | ✅ only where a waypoint is deployed (and always at ingress gateways) |
| Resource cost @1k rps (Istio benchmarks) | ~0.20 vCPU / 60 MB **per pod** | ~0.06 vCPU / 12 MB **per node** (+0.25 vCPU / 60 MB per waypoint) |
| Upgrades | Restart every workload to get the new proxy | Upgrade ztunnel DaemonSet / waypoints; apps untouched |
| Maturity | Battle-tested since 2017, every feature | GA since 1.24; a few features are still sidecar-only (check docs) |
| Managed on AKS add-on | ✅ | ❌ add-on is sidecar-only (managed ambient: Azure Kubernetes Application Network, preview) |

**Rule of thumb (2026):** new clusters that need mTLS and observability everywhere and L7 in only a few places
should **start with ambient**. Use sidecars if you need a feature ambient lacks, run VMs or multi-cluster setups
that ambient does not cover yet, or want the AKS-managed add-on.

## 3. Life of a request in this demo

```mermaid
sequenceDiagram
    participant U as User (curl / browser)
    participant G as Ingress Gateway (Envoy)
    participant P as nginx proxy (sidecar or ztunnel)
    participant N as nginx v1/v2/v3
    U->>G: GET / (plain HTTP)
    Note over G: Gateway: accept :80<br/>VirtualService: pick v1/v2/v3 by weight or header<br/>Apply faults, timeouts, retries, circuit breaker
    G->>P: mTLS (gateway identity)
    Note over P: PeerAuthentication: require mTLS<br/>AuthorizationPolicy: is the caller allowed?
    P->>N: localhost / pod
    N-->>U: "App version: v2"
    Note over G,P: Both emit metrics, logs and traces → Prometheus / Kiali / Grafana
```

## Istio resources used in this repo

| Resource | Answers the question | File |
|---|---|---|
| `Gateway` | Which ports/hosts are open at the edge? | [gateway.yaml](../features/00-baseline/gateway.yaml) |
| `VirtualService` | **Where** should this request go? | [virtual-service.yaml](../features/00-baseline/virtual-service.yaml) |
| `DestinationRule` | **How** do we talk to the destination (subsets, pools, outlier detection)? | [destination-rule.yaml](../features/00-baseline/destination-rule.yaml) |
| `PeerAuthentication` | Must callers use mTLS? | [peer-authentication.yaml](../features/05-mtls-strict/peer-authentication.yaml) |
| `AuthorizationPolicy` | **Who** may call this workload? | [authorization-policy.yaml](../features/06-authorization/authorization-policy.yaml) |

> **Gateway API:** Istio also supports the Kubernetes Gateway API (`Gateway`, `HTTPRoute`), the long-term
> standard and the preferred API for ambient waypoints. This repo uses the classic Istio APIs because they
> work unchanged on istioctl, Helm *and* the AKS add-on.
