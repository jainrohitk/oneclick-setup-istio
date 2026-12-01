# Feature playbook

Each folder is one Istio capability, shown with the smallest manifest that demonstrates it.
Apply a feature, observe it, then `reset`.

```bash
features/apply.sh list            # show features
features/apply.sh <feature>       # apply one on top of the baseline
features/apply.sh reset           # back to the baseline (30/30/40 split, no policies)
```

> Routing features (01–04) replace the `nginx` VirtualService/DestinationRule, so the latest one applied wins.
> Security features (05–06) **stack** on top of whatever routing is active.

| # | Feature | Istio resource | Business value | Works in ambient? |
|---|---------|----------------|----------------|-------------------|
| 00 | Weighted canary | VirtualService + DestinationRule | Ship new versions to a % of users, roll back in seconds | ✅ (at the gateway) |
| 01 | Header-based canary | VirtualService `match` | Dark launch to testers before any customer sees it | ✅ |
| 02 | Fault injection | VirtualService `fault` | Chaos testing without code changes | ✅ |
| 03 | Timeouts & retries | VirtualService `timeout`/`retries` | Absorb transient failures, avoid request pile-ups | ✅ |
| 04 | Circuit breaker | DestinationRule `trafficPolicy` | Contain overload instead of cascading failure | ✅ |
| 05 | Strict mTLS | PeerAuthentication | Encrypt + authenticate every hop (zero trust) | ✅ (ztunnel) |
| 06 | Authorization | AuthorizationPolicy | Least-privilege, identity-based access | ✅ L4 via ztunnel, L7 rules need a waypoint |

```mermaid
flowchart LR
    U([User]) -->|HTTP| GW[Ingress Gateway<br/>01-04 applied here]
    GW -->|mTLS| V1[nginx v1]
    GW -->|mTLS| V2[nginx v2]
    GW -->|mTLS| V3[nginx v3]
    L([legacy pod<br/>outside mesh]) -. plain text<br/>blocked by 05 .-> V1
    M([mesh-client pod]) -. denied by 06 .-> V1
```

---

## 00-baseline

**What:** a `Gateway` exposes port 80, a `DestinationRule` defines subsets `v1/v2/v3` by the `version` label,
and a `VirtualService` splits traffic 30/30/40.

**Try it:**
```bash
scripts/try.sh traffic 200
#   v1       61  (30%)
#   v2       58  (29%)
#   v3       81  (40%)
```
Edit the weights in [virtual-service.yaml](00-baseline/virtual-service.yaml) and run `features/apply.sh reset`.
The split changes within seconds, with no pod restarts and no extra replicas. That is the key difference from
replica-count canaries in plain Kubernetes.

**Kiali:** Graph → namespace `demo` → *Versioned app graph* → Display: *Traffic Distribution*, *Traffic Animation*.

![Kiali mesh view](../images/mesh-view-kiali.jpg)

## 01-header-canary

**What:** requests with `x-canary: true` go to v3, everyone else to v1.

```bash
features/apply.sh 01-header-canary
scripts/try.sh header
```
**Real world:** set the header from your login service for employees or beta users, then switch to weights for a gradual rollout.

## 02-fault-injection

**What:** 50% of requests get a 2s delay and 10% get HTTP 503, injected by the proxy without changing app code.

```bash
features/apply.sh 02-fault-injection
scripts/try.sh latency 20
#   HTTP 200  0.004s
#   HTTP 200  2.006s
#   HTTP 503  0.002s
```
**Real world:** verify that your callers time out, retry and degrade gracefully *before* production does it for you.
Scope faults with a header `match` so only test traffic is affected.

## 03-timeouts-retries

**What:** 3s overall deadline, up to 3 retries (1s each) on 5xx, resets and connect failures.

```bash
features/apply.sh 03-timeouts-retries
scripts/try.sh routes        # shows timeout / retryOn / numRetries in the live Envoy config
scripts/try.sh traffic 200 & kubectl rollout restart -n demo deploy/nginx-v2; wait
```
**Notes:**
- Istio already retries **twice by default**. Make the policy explicit so it is reviewed and versioned.
- Retries multiply load. Only retry idempotent requests, and keep `attempts × perTryTimeout ≤ timeout`.
- Injected faults (02) are applied *before* the router, so they are not retried. That is why this demo uses a rolling restart instead.

## 04-circuit-breaker

**What:** at most 1 connection and 1 pending request to nginx, and pods with 3 consecutive 5xx are ejected for 30s.

```bash
features/apply.sh 04-circuit-breaker
scripts/try.sh load
#   Code 200 : 31 (62.0 %)
#   Code 503 : 19 (38.0 %)     <- shed by the circuit breaker (Envoy flag "UO")
```
**Real world:** size limits from load tests. Too-tight limits cause self-inflicted outages.

## 05-mtls-strict

**What:** `PeerAuthentication` in `STRICT` mode makes nginx accept only mutual-TLS traffic from mesh workloads.

```bash
scripts/try.sh from-legacy     # before: HTTP 200 (PERMISSIVE accepts plain text)
features/apply.sh 05-mtls-strict
scripts/try.sh from-legacy     # after:  FAILED ... Connection reset by peer
scripts/try.sh traffic 20      # gateway traffic still works (it speaks mTLS)
```
**Real world:** Istio defaults to `PERMISSIVE` so you can migrate gradually. Watch Kiali's lock icons or the
`connection_security_policy` metric until all traffic is mTLS, then switch to `STRICT`, one namespace at a time.

## 06-authorization

**What:** an `AuthorizationPolicy` lets only the ingress gateway's namespace reach nginx. Identity comes from the
SPIFFE certificate, not from IP addresses.

```bash
scripts/try.sh from-mesh       # before: HTTP 200
features/apply.sh 06-authorization
scripts/try.sh from-mesh       # after:  HTTP 403 (sidecar) or connection reset (ambient, L4)
scripts/try.sh traffic 20      # gateway traffic still allowed
```
**Real world:** start with an `ALLOW` policy per workload, use `action: AUDIT` or dry-run
(`istio.io/dry-run: "true"` annotation) first, then enforce. In ambient mode, deploy a **waypoint** for L7 rules
(paths, methods, JWT claims).

---

Clean up: `features/apply.sh reset`
