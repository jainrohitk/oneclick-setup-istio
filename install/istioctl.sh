#!/usr/bin/env bash
# Install Istio with istioctl.
# Usage: install/istioctl.sh [sidecar|ambient]
# Docs:  https://istio.io/latest/docs/setup/install/istioctl/
#        https://istio.io/latest/docs/ambient/install/istioctl/
# shellcheck disable=SC2034 # mesh settings below are consumed by save_mesh_env
# shellcheck source=lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

MESH_MODE="${1:-sidecar}"
[[ "${MESH_MODE}" =~ ^(sidecar|ambient)$ ]] || die "Mode must be 'sidecar' or 'ambient'."

require_cluster
require curl
ensure_istioctl

log "Pre-flight check"
istioctl x precheck

PROFILE="default"
[[ "${MESH_MODE}" == "ambient" ]] && PROFILE="ambient"

# The ambient profile ships without an ingress gateway, so enable one explicitly
# to keep the demo identical across modes.
OVERLAY="$(mktemp)"
trap 'rm -f "${OVERLAY}"' EXIT
cat >"${OVERLAY}" <<EOF
apiVersion: install.istio.io/v1alpha1
kind: IstioOperator
spec:
  profile: ${PROFILE}
  meshConfig:
    accessLogFile: /dev/stdout
  components:
    ingressGateways:
    - name: istio-ingressgateway
      enabled: true
EOF

log "Installing Istio ${ISTIO_VERSION} (${MESH_MODE} mode, profile=${PROFILE})"
istioctl install -f "${OVERLAY}" --skip-confirmation

log "Verifying installation"
kubectl -n istio-system wait --for=condition=Available deploy --all --timeout=300s
[[ "${MESH_MODE}" == "ambient" ]] && kubectl -n istio-system rollout status ds/ztunnel --timeout=300s
kubectl get pods -n istio-system

INSTALL_METHOD="istioctl"
ISTIO_SYSTEM_NS="istio-system"
GATEWAY_NS="istio-system"
GATEWAY_SVC="istio-ingressgateway"
GATEWAY_SELECTOR="ingressgateway"
if [[ "${MESH_MODE}" == "ambient" ]]; then
  NS_LABEL="istio.io/dataplane-mode=ambient"
else
  NS_LABEL="istio-injection=enabled"
fi
save_mesh_env
