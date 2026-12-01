#!/usr/bin/env bash
# Shared helpers. Source this file; do not execute it directly.
# shellcheck disable=SC2034

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MESH_ENV_FILE="${ROOT_DIR}/.mesh.env"

# shellcheck source=../config.env
source "${ROOT_DIR}/config.env"

log()  { printf '\n\033[1;36m==> %s\033[0m\n' "$*"; }
warn() { printf '\033[1;33m[warn] %s\033[0m\n' "$*" >&2; }
die()  { printf '\033[1;31m[error] %s\033[0m\n' "$*" >&2; exit 1; }

require() {
  local cmd
  for cmd in "$@"; do
    command -v "$cmd" >/dev/null 2>&1 || die "'$cmd' is required but not installed."
  done
}

require_cluster() {
  require kubectl
  kubectl cluster-info >/dev/null 2>&1 || die "Cannot reach a Kubernetes cluster. Check your kubeconfig context."
}

# Install scripts record how the mesh was installed, so that every other script
# (deploy, features, uninstall) works for istioctl, helm and AKS alike.
save_mesh_env() {
  cat >"${MESH_ENV_FILE}" <<EOF
INSTALL_METHOD=${INSTALL_METHOD}
MESH_MODE=${MESH_MODE}
ISTIO_SYSTEM_NS=${ISTIO_SYSTEM_NS}
GATEWAY_NS=${GATEWAY_NS}
GATEWAY_SVC=${GATEWAY_SVC}
GATEWAY_SELECTOR=${GATEWAY_SELECTOR}
NS_LABEL=${NS_LABEL}
EOF
  log "Saved mesh settings to .mesh.env"
  cat "${MESH_ENV_FILE}"
}

load_mesh_env() {
  [[ -f "${MESH_ENV_FILE}" ]] || die "No .mesh.env found. Install Istio first (see README)."
  # shellcheck source=/dev/null
  source "${MESH_ENV_FILE}"
}

# Replaces __PLACEHOLDERS__ in manifests and prints the result to stdout.
# Source files are never modified.
render() {
  sed -e "s|__GATEWAY_SELECTOR__|${GATEWAY_SELECTOR}|g" \
      -e "s|__GATEWAY_NS__|${GATEWAY_NS}|g" \
      "$@"
}

# Prints the gateway's external IP/hostname, or nothing if it has none yet.
gateway_address() {
  kubectl -n "${GATEWAY_NS}" get svc "${GATEWAY_SVC}" \
    -o jsonpath='{.status.loadBalancer.ingress[0].ip}{.status.loadBalancer.ingress[0].hostname}' 2>/dev/null || true
}

wait_for_gateway_address() {
  local addr="" _
  for _ in $(seq 1 "${GATEWAY_WAIT_ATTEMPTS:-12}"); do
    addr="$(gateway_address)"
    [[ -n "${addr}" ]] && { echo "${addr}"; return 0; }
    sleep 5
  done
  return 1
}

istio_minor() { echo "${ISTIO_VERSION%.*}"; }

is_kind_cluster() {
  kubectl get nodes -o jsonpath='{.items[0].spec.providerID}' 2>/dev/null | grep -q '^kind://'
}

# kind has no LoadBalancer: pin the gateway's HTTP NodePort to the port that
# install/cluster-kind.sh maps to localhost.
expose_gateway_on_kind() {
  kubectl -n "${GATEWAY_NS}" patch svc "${GATEWAY_SVC}" \
    -p "{\"spec\":{\"ports\":[{\"port\":80,\"nodePort\":${KIND_GATEWAY_NODEPORT}}]}}" >/dev/null
}

# Base URL of the app via the gateway: GATEWAY_URL override > LoadBalancer > kind localhost.
gateway_url() {
  if [[ -n "${GATEWAY_URL:-}" ]]; then echo "${GATEWAY_URL%/}"; return 0; fi
  local addr; addr="$(gateway_address)"
  if [[ -n "${addr}" ]]; then echo "http://${addr}"; return 0; fi
  if is_kind_cluster; then echo "http://localhost:${KIND_HTTP_PORT}"; return 0; fi
  return 1
}

# Downloads istioctl for ISTIO_VERSION into .bin/ (only if not already there).
ensure_istioctl() {
  local dir="${ROOT_DIR}/.bin/istio-${ISTIO_VERSION}"
  if [[ ! -x "${dir}/bin/istioctl" ]]; then
    log "Downloading istioctl ${ISTIO_VERSION}"
    mkdir -p "${ROOT_DIR}/.bin"
    (cd "${ROOT_DIR}/.bin" && curl -sSL https://istio.io/downloadIstio | ISTIO_VERSION="${ISTIO_VERSION}" sh - >/dev/null)
  fi
  export PATH="${dir}/bin:${PATH}"
  istioctl version --remote=false
}
