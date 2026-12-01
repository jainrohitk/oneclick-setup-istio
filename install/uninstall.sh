#!/usr/bin/env bash
# Remove the demo app, addons and Istio, using the method recorded in .mesh.env.
# Usage: install/uninstall.sh
# shellcheck source=lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

load_mesh_env

log "Removing demo namespaces"
kubectl delete namespace "${APP_NS}" "${LEGACY_NS}" --ignore-not-found --timeout=180s

log "Removing addons"
BASE="https://raw.githubusercontent.com/istio/istio/release-$(istio_minor)/samples/addons"
for addon in kiali grafana prometheus jaeger; do
  kubectl delete -f "${BASE}/${addon}.yaml" --ignore-not-found >/dev/null 2>&1 || true
done

case "${INSTALL_METHOD}" in
  istioctl)
    ensure_istioctl
    istioctl uninstall --purge --skip-confirmation
    kubectl delete namespace istio-system --ignore-not-found
    ;;
  helm)
    helm uninstall istio-ingress -n istio-ingress || true
    helm uninstall ztunnel -n istio-system 2>/dev/null || true
    helm uninstall istio-cni -n istio-system 2>/dev/null || true
    helm uninstall istiod -n istio-system || true
    helm uninstall istio-base -n istio-system || true
    kubectl delete namespace istio-ingress istio-system --ignore-not-found
    # Helm keeps CRDs on uninstall; remove them explicitly.
    CRDS="$(kubectl get crd -o name | grep 'istio.io' || true)"
    # shellcheck disable=SC2086
    [[ -n "${CRDS}" ]] && kubectl delete ${CRDS}
    ;;
  aks)
    require az
    az aks mesh disable -g "${AKS_RESOURCE_GROUP}" -n "${AKS_CLUSTER}" --yes
    warn "Cluster kept. Delete everything with: az group delete -n ${AKS_RESOURCE_GROUP} --yes --no-wait"
    ;;
  *) die "Unknown INSTALL_METHOD '${INSTALL_METHOD}'" ;;
esac

rm -f "${MESH_ENV_FILE}"
log "Uninstall complete"
