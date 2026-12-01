#!/usr/bin/env bash
# Enable the managed Istio add-on (Azure Service Mesh) on AKS.
# Creates the cluster if it does not exist. Sidecar mode only (the add-on does
# not offer ambient mode).
# Usage: install/aks.sh
# Docs:  https://learn.microsoft.com/azure/aks/istio-deploy-addon
# shellcheck disable=SC2034 # mesh settings below are consumed by save_mesh_env
# shellcheck source=lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

require az kubectl

RG="${AKS_RESOURCE_GROUP}"
CLUSTER="${AKS_CLUSTER}"
REV_ARGS=()
[[ -n "${AKS_MESH_REVISION}" ]] && REV_ARGS=(--revision "${AKS_MESH_REVISION}")

log "Available mesh revisions in ${AKS_LOCATION}"
az aks mesh get-revisions --location "${AKS_LOCATION}" -o table || true

if az aks show -g "${RG}" -n "${CLUSTER}" -o none 2>/dev/null; then
  MODE="$(az aks show -g "${RG}" -n "${CLUSTER}" --query 'serviceMeshProfile.mode' -o tsv)"
  if [[ "${MODE}" == "Istio" ]]; then
    log "Istio add-on already enabled on ${CLUSTER}"
  else
    log "Enabling Istio add-on on existing cluster ${CLUSTER}"
    az aks mesh enable -g "${RG}" -n "${CLUSTER}" ${REV_ARGS[@]+"${REV_ARGS[@]}"}
  fi
else
  log "Creating resource group ${RG} and AKS cluster ${CLUSTER} with Istio add-on"
  az group create -n "${RG}" -l "${AKS_LOCATION}" -o none
  az aks create -g "${RG}" -n "${CLUSTER}" -l "${AKS_LOCATION}" \
    --enable-asm ${REV_ARGS[@]+"${REV_ARGS[@]}"} \
    --node-count 3 --generate-ssh-keys -o none
fi

az aks get-credentials -g "${RG}" -n "${CLUSTER}" --overwrite-existing

EXTERNAL_ENABLED="$(az aks show -g "${RG}" -n "${CLUSTER}" \
  --query "serviceMeshProfile.istio.components.ingressGateways[?mode=='External'].enabled | [0]" -o tsv)"
if [[ "${EXTERNAL_ENABLED}" != "true" ]]; then
  log "Enabling external ingress gateway"
  az aks mesh enable-ingress-gateway -g "${RG}" -n "${CLUSTER}" --ingress-gateway-type external
fi

REVISION="$(az aks show -g "${RG}" -n "${CLUSTER}" --query 'serviceMeshProfile.istio.revisions[0]' -o tsv)"
[[ -n "${REVISION}" ]] || die "Could not detect the Istio revision."
log "Control plane revision: ${REVISION}"
kubectl get pods -n aks-istio-system
kubectl get svc -n aks-istio-ingress

INSTALL_METHOD="aks"
MESH_MODE="sidecar"
ISTIO_SYSTEM_NS="aks-istio-system"
GATEWAY_NS="aks-istio-ingress"
GATEWAY_SVC="aks-istio-ingressgateway-external"
GATEWAY_SELECTOR="aks-istio-ingressgateway-external"
# The add-on requires the revision label; `istio-injection=enabled` does not work.
NS_LABEL="istio.io/rev=${REVISION}"
save_mesh_env
