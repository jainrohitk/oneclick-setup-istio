#!/usr/bin/env bash
# Install Istio with Helm (recommended for production / GitOps).
# Usage: install/helm.sh [sidecar|ambient]
# Docs:  https://istio.io/latest/docs/setup/install/helm/
#        https://istio.io/latest/docs/ambient/install/helm/
# shellcheck disable=SC2034 # mesh settings below are consumed by save_mesh_env
# shellcheck source=lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

MESH_MODE="${1:-sidecar}"
[[ "${MESH_MODE}" =~ ^(sidecar|ambient)$ ]] || die "Mode must be 'sidecar' or 'ambient'."

require_cluster
require helm

log "Adding Istio Helm repo"
helm repo add istio https://blob.istio.io/istio-release/charts >/dev/null 2>&1 || true
helm repo update istio >/dev/null

# `upgrade --install` makes every step idempotent: re-running the script is safe.
HELM=(helm upgrade --install --version "${ISTIO_VERSION}" --wait)
PROFILE_ARGS=()
[[ "${MESH_MODE}" == "ambient" ]] && PROFILE_ARGS=(--set profile=ambient)

log "1/4 istio-base (CRDs + cluster roles)"
"${HELM[@]}" istio-base istio/base -n istio-system --create-namespace

log "2/4 istiod (control plane)"
"${HELM[@]}" istiod istio/istiod -n istio-system ${PROFILE_ARGS[@]+"${PROFILE_ARGS[@]}"} \
  --set meshConfig.accessLogFile=/dev/stdout

if [[ "${MESH_MODE}" == "ambient" ]]; then
  log "3/4 istio-cni + ztunnel (ambient data plane)"
  "${HELM[@]}" istio-cni istio/cni -n istio-system --set profile=ambient
  "${HELM[@]}" ztunnel istio/ztunnel -n istio-system
else
  log "3/4 sidecar mode: data plane is injected per pod, nothing to install"
fi

log "4/4 ingress gateway"
# No --wait here: clusters without a LoadBalancer (kind, minikube) would hang.
helm upgrade --install --version "${ISTIO_VERSION}" istio-ingress istio/gateway \
  -n istio-ingress --create-namespace
kubectl -n istio-ingress rollout status deploy/istio-ingress --timeout=300s

helm ls -n istio-system
kubectl get pods -n istio-system
kubectl get pods -n istio-ingress

INSTALL_METHOD="helm"
ISTIO_SYSTEM_NS="istio-system"
GATEWAY_NS="istio-ingress"
GATEWAY_SVC="istio-ingress"
GATEWAY_SELECTOR="ingress"   # chart default label: istio=<release name without "istio-">
if [[ "${MESH_MODE}" == "ambient" ]]; then
  NS_LABEL="istio.io/dataplane-mode=ambient"
else
  NS_LABEL="istio-injection=enabled"
fi
save_mesh_env
