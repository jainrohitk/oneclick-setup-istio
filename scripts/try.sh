#!/usr/bin/env bash
# Generate and inspect traffic for the demos.
# Usage: scripts/try.sh <command>
#   traffic [N]   send N requests (default 100) via the gateway, count versions
#   header        compare requests with and without "x-canary: true"
#   latency [N]   show per-request status + time (fault injection / timeouts)
#   load          burst concurrent requests with fortio (circuit breaker)
#   from-legacy   call the app from a pod OUTSIDE the mesh (mTLS demo)
#   from-mesh     call the app from a pod INSIDE the mesh (authz demo)
#   routes        show the gateway's live route config (timeouts/retries)
#   logs          tail the gateway access log
#   dashboard [x] open kiali (default), grafana or prometheus (downloads istioctl if needed)
# Set GATEWAY_URL to override the address (e.g. http://localhost:8080).
# shellcheck source=../install/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/../install/lib.sh"

require_cluster
load_mesh_env

CMD="${1:-traffic}"
CURL_IMAGE="curlimages/curl:latest"
APP_URL="http://nginxsvc.${APP_NS}.svc.cluster.local/"

gateway_base_url() {
  gateway_url || die "Gateway has no external address. Port-forward and set GATEWAY_URL (see README)."
}

version_of() { grep -o 'App version: v[0-9]*' | awk '{print $3}'; }

# Starts (once) a long-running curl pod in the given namespace.
client_pod() {
  local ns="$1" name="$2"
  kubectl create namespace "${ns}" --dry-run=client -o yaml | kubectl apply -f - >/dev/null
  if ! kubectl get pod -n "${ns}" "${name}" >/dev/null 2>&1; then
    kubectl run "${name}" -n "${ns}" --image="${CURL_IMAGE}" --restart=Never \
      --command -- sleep 1d >/dev/null
  fi
  kubectl wait -n "${ns}" --for=condition=Ready "pod/${name}" --timeout=120s >/dev/null
}

in_pod_curl() {
  local ns="$1" name="$2" out
  client_pod "${ns}" "${name}"
  echo "curl ${APP_URL}  (from ${ns}/${name})"
  if out="$(kubectl exec -n "${ns}" "${name}" -c "${name}" -- \
      curl -sS -o /dev/null -w '%{http_code}' --max-time 5 "${APP_URL}" 2>&1)"; then
    echo "  -> HTTP ${out}"
  else
    echo "  -> BLOCKED: $(grep -o 'curl: ([0-9]*).*' <<<"${out}" | head -1)"
  fi
}

case "${CMD}" in
  traffic)
    N="${2:-100}"; URL="$(gateway_base_url)"
    log "Sending ${N} requests to ${URL}"
    for _ in $(seq 1 "${N}"); do
      curl -s --max-time 5 "${URL}/" | version_of || echo "error"
    done | sort | uniq -c | awk -v n="${N}" '{printf "  %-6s %4d  (%d%%)\n", $2, $1, $1*100/n}'
    ;;
  header)
    URL="$(gateway_base_url)"
    log "20 requests WITHOUT header"
    for _ in $(seq 1 20); do curl -s "${URL}/" | version_of || echo "error"; done | sort | uniq -c
    log "20 requests WITH 'x-canary: true'"
    for _ in $(seq 1 20); do curl -s -H 'x-canary: true' "${URL}/" | version_of || echo "error"; done | sort | uniq -c
    ;;
  latency)
    N="${2:-20}"; URL="$(gateway_base_url)"
    log "Status and latency for ${N} requests"
    for _ in $(seq 1 "${N}"); do
      curl -s -o /dev/null --max-time 10 -w '  HTTP %{http_code}  %{time_total}s\n' "${URL}/" || true
    done
    ;;
  load)
    log "Bursting 5 concurrent connections x 50 requests through the gateway (fortio)"
    kubectl create namespace "${LEGACY_NS}" --dry-run=client -o yaml | kubectl apply -f - >/dev/null
    kubectl delete pod -n "${LEGACY_NS}" fortio --ignore-not-found >/dev/null
    kubectl run fortio -n "${LEGACY_NS}" --image=fortio/fortio --restart=Never --attach --rm -q -- \
      load -c 5 -qps 0 -n 50 "http://${GATEWAY_SVC}.${GATEWAY_NS}.svc.cluster.local/" 2>&1 \
      | grep -E '^Code [0-9]+' || true
    echo "Code 503 responses = requests shed by the circuit breaker."
    ;;
  from-legacy) in_pod_curl "${LEGACY_NS}" legacy-client ;;
  from-mesh)   in_pod_curl "${APP_NS}" mesh-client ;;
  routes)
    ensure_istioctl >/dev/null
    POD="$(kubectl get pod -n "${GATEWAY_NS}" -l "istio=${GATEWAY_SELECTOR}" -o jsonpath='{.items[0].metadata.name}')"
    istioctl proxy-config routes "${POD}.${GATEWAY_NS}" -o json \
      | grep -E '"(timeout|retryOn|numRetries|perTryTimeout)"' | sed 's/^ */  /'
    ;;
  logs)
    kubectl logs -n "${GATEWAY_NS}" -l "istio=${GATEWAY_SELECTOR}" -f --tail=20
    ;;
  dashboard)
    ensure_istioctl >/dev/null
    istioctl dashboard "${2:-kiali}"
    ;;
  *) sed -n '2,13p' "${BASH_SOURCE[0]}"; exit 1 ;;
esac
