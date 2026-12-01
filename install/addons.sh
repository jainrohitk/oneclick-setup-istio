#!/usr/bin/env bash
# Install the Istio sample observability addons: Prometheus, Grafana, Kiali
# (and Jaeger with --tracing). These are DEMO-grade (single replica, no
# persistence, no auth). For production use a managed/hardened stack.
# Usage: install/addons.sh [--tracing]
# shellcheck source=lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

require_cluster
load_mesh_env

if [[ "${INSTALL_METHOD}" == "aks" ]]; then
  warn "On AKS, prefer Azure Monitor managed Prometheus + Azure Managed Grafana:"
  warn "  https://learn.microsoft.com/azure/aks/istio-metrics-managed-prometheus"
  warn "The sample addons below expect istiod in 'istio-system' and may need tweaks for 'aks-istio-system'."
fi

BASE="https://raw.githubusercontent.com/istio/istio/release-$(istio_minor)/samples/addons"
ADDONS=(prometheus grafana kiali)
[[ "${1:-}" == "--tracing" ]] && ADDONS+=(jaeger)

for addon in "${ADDONS[@]}"; do
  log "Installing ${addon}"
  kubectl apply -f "${BASE}/${addon}.yaml"
done

kubectl -n istio-system rollout status deploy/kiali --timeout=300s

cat <<EOF

Open the dashboards (each command blocks; run in its own terminal):
  istioctl dashboard kiali        # http://localhost:20001
  istioctl dashboard grafana      # http://localhost:3000
  istioctl dashboard prometheus   # http://localhost:9090
No istioctl? Use: kubectl -n istio-system port-forward svc/kiali 20001:20001
EOF
