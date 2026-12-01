#!/usr/bin/env bash
# Deploy the demo app (nginx v1/v2/v3) into the mesh with the baseline routing.
# Works for any install method/mode recorded in .mesh.env.
# Usage: app/deploy.sh
# shellcheck source=../install/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/../install/lib.sh"

require_cluster
load_mesh_env

log "Creating namespace '${APP_NS}' and enrolling it in the mesh (${NS_LABEL})"
kubectl create namespace "${APP_NS}" --dry-run=client -o yaml | kubectl apply -f -
# Exactly one enrolment label must be set; clear the others to avoid conflicts.
kubectl label namespace "${APP_NS}" istio-injection- istio.io/rev- istio.io/dataplane-mode- >/dev/null 2>&1 || true
kubectl label namespace "${APP_NS}" "${NS_LABEL}" --overwrite

log "Deploying nginx v1, v2, v3"
EXISTING="$(kubectl get deploy -n "${APP_NS}" -l app=nginx -o name 2>/dev/null || true)"
kubectl apply -n "${APP_NS}" -f "${ROOT_DIR}/app/k8s/"
# On re-runs, restart so pods pick up a (possibly changed) mesh enrolment.
[[ -n "${EXISTING}" ]] && kubectl rollout restart -n "${APP_NS}" deploy -l app=nginx >/dev/null
for v in v1 v2 v3; do
  kubectl rollout status -n "${APP_NS}" "deploy/nginx-${v}" --timeout=300s
done

log "Applying baseline routing (Gateway + DestinationRule + 30/30/40 weighted VirtualService)"
"${ROOT_DIR}/features/apply.sh" reset

kubectl get pods -n "${APP_NS}" -o wide
if [[ "${MESH_MODE}" == "sidecar" ]]; then
  echo "Tip: READY should show 2/2 (app + istio-proxy sidecar)."
else
  echo "Tip: READY shows 1/1 in ambient mode: no sidecar, traffic is captured by ztunnel on the node."
fi

if is_kind_cluster; then
  expose_gateway_on_kind
  log "kind cluster detected: gateway mapped to localhost"
  echo "App URL: http://localhost:${KIND_HTTP_PORT}/   (open it in your browser)"
  echo "Try:     scripts/try.sh traffic"
  echo "Note:    port mapping exists only if the cluster was created by install/cluster-kind.sh."
  exit 0
fi

log "Waiting for the gateway address"
if ADDR="$(wait_for_gateway_address)"; then
  echo "App URL: http://${ADDR}/"
  echo "Try:     scripts/try.sh traffic"
else
  warn "No external IP (normal on minikube/k3d without a LoadBalancer). Port-forward instead:"
  echo "  kubectl -n ${GATEWAY_NS} port-forward svc/${GATEWAY_SVC} 8080:80"
  echo "  GATEWAY_URL=http://localhost:8080 scripts/try.sh traffic"
fi
