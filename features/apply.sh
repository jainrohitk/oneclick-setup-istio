#!/usr/bin/env bash
# Apply an Istio feature demo on top of the baseline, or reset to the baseline.
# Usage: features/apply.sh list | reset | <feature-folder>
#   e.g. features/apply.sh 05-mtls-strict
# Features that replace the VirtualService/DestinationRule swap routing; security
# features (mTLS, authz) stack. `reset` always returns to a clean baseline.
# shellcheck source=../install/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/../install/lib.sh"

FEATURES_DIR="${ROOT_DIR}/features"
TARGET="${1:-list}"
TARGET="${TARGET%/}"; TARGET="${TARGET##*/}"

if [[ "${TARGET}" == "list" ]]; then
  echo "Available features:"
  for d in "${FEATURES_DIR}"/[0-9][0-9]-*/; do
    d="${d%/}"; echo "  ${d##*/}"
  done
  echo "  reset   (back to baseline)"
  exit 0
fi

require_cluster
load_mesh_env

apply_dir() {
  local f
  for f in "$1"/*.yaml; do
    render "$f" | kubectl apply -n "${APP_NS}" -f -
  done
}

if [[ "${TARGET}" == "reset" ]]; then
  log "Removing security feature resources"
  kubectl delete -n "${APP_NS}" peerauthentication,authorizationpolicy \
    -l oneclick-istio/feature=true --ignore-not-found
  log "Applying baseline"
  apply_dir "${FEATURES_DIR}/00-baseline"
  exit 0
fi

[[ -d "${FEATURES_DIR}/${TARGET}" ]] || die "Unknown feature '${TARGET}'. Run: features/apply.sh list"
log "Applying feature ${TARGET}"
apply_dir "${FEATURES_DIR}/${TARGET}"
echo "Next: see features/README.md#${TARGET} for how to observe it."
