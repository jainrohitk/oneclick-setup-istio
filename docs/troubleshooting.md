# Troubleshooting

Start every investigation with these three commands:

```bash
istioctl analyze -n demo          # config mistakes (missing subsets, bad selectors, conflicts)
istioctl proxy-status             # are all proxies SYNCED with istiod?
scripts/try.sh logs               # gateway access log, including Envoy response flags
```

| Symptom | Likely cause | Fix |
|---|---|---|
| Pods show `1/1` in sidecar mode | Namespace not labelled, or pods created before the label | `kubectl get ns demo --show-labels`; re-run `app/deploy.sh` (it restarts pods) |
| AKS: no sidecar injected | Used `istio-injection=enabled` | The add-on needs `istio.io/rev=asm-X-Y`. `app/deploy.sh` sets it from `.mesh.env` |
| Gateway `EXTERNAL-IP` stays `<pending>` | No LoadBalancer (minikube, k3d, bare metal) | `kubectl -n <gw-ns> port-forward svc/<gw-svc> 8080:80` and `GATEWAY_URL=http://localhost:8080` (or `minikube tunnel`). On kind, use `install/cluster-kind.sh`, which maps the gateway to `localhost:8080` |
| `install/cluster-kind.sh` fails: port is already allocated | Something else uses port 8080 | `install/cluster-kind.sh delete`, then `KIND_HTTP_PORT=9090 ./oneclick.sh kind` |
| `http://localhost:8080` does not answer on kind | Cluster was created with plain `kind create cluster` (no port mapping) | Recreate with `install/cluster-kind.sh`, or port-forward as above |
| kind pods `Pending` / install times out | Docker has too little CPU/RAM | Give Docker ≥ 4 CPUs / 8 GB, or `KIND_WORKERS=0` and `--no-addons` |
| `404` from the gateway | Gateway selector does not match the gateway pod labels, or VS not bound to the gateway | `kubectl get pod -n <gw-ns> --show-labels`; compare with `GATEWAY_SELECTOR` in `.mesh.env` |
| `503` with flag `NR` | No route: VirtualService or host mismatch | `istioctl analyze`; check `hosts`/`gateways` in the VS |
| `503` with flag `UH` / `no healthy upstream` | Subset labels match no ready pods | `kubectl get pods -l app=nginx --show-labels` |
| `503` with flag `UO` | Circuit breaker overflow (expected in feature 04) | `features/apply.sh reset` |
| `403 RBAC: access denied` | AuthorizationPolicy denies the caller | `features/apply.sh reset`; inspect with `istioctl x authz check <pod>` |
| `Connection reset by peer` from a non-mesh pod | STRICT mTLS (expected in feature 05) | Move the caller into the mesh or use PERMISSIVE |
| Ambient: L7 rules have no effect for pod-to-pod traffic | No waypoint deployed | `istioctl waypoint apply -n demo --enroll-namespace` |
| Job/CronJob never completes (sidecar) | Sidecar keeps running | Enable native sidecars (K8s ≥ 1.29, `ENABLE_NATIVE_SIDECARS=true` on istiod) or use ambient mode |

**Envoy response flags** (in access logs) are the fastest way to tell mesh issues from app issues:
`UO` overflow · `UF` upstream connect failure · `UH` no healthy upstream · `NR` no route · `URX` retry limit exceeded · `DC` downstream disconnect.
