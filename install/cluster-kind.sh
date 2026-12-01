#!/usr/bin/env bash
# Create (or delete) a free local Kubernetes cluster with kind, ready for Istio.
# The ingress gateway is mapped to http://localhost:${KIND_HTTP_PORT}, so no
# LoadBalancer or port-forward is needed.
# Usage: install/cluster-kind.sh [create|delete]
# Needs: Docker (4 CPUs / 8 GB recommended), kind, kubectl.
# shellcheck source=lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

ACTION="${1:-create}"

if ! command -v kind >/dev/null 2>&1; then
  die "'kind' is not installed. Install it, then re-run:
    macOS:   brew install kind
    Windows: choco install kind   (or winget install Kubernetes.kind), run scripts from WSL2 or Git Bash
    Linux:   https://kind.sigs.k8s.io/docs/user/quick-start/#installation"
fi
require docker kubectl
docker info >/dev/null 2>&1 || die "Docker is not running. Start Docker Desktop / the Docker daemon first."

cluster_exists() { kind get clusters 2>/dev/null | grep -qx "${KIND_CLUSTER_NAME}"; }

case "${ACTION}" in
  create)
    if cluster_exists; then
      log "kind cluster '${KIND_CLUSTER_NAME}' already exists, reusing it"
      kubectl config use-context "kind-${KIND_CLUSTER_NAME}" >/dev/null
    else
      log "Creating kind cluster '${KIND_CLUSTER_NAME}' (1 control plane + ${KIND_WORKERS} workers)"
      CONFIG="$(mktemp)"
      trap 'rm -f "${CONFIG}"' EXIT
      {
        echo "kind: Cluster"
        echo "apiVersion: kind.x-k8s.io/v1alpha4"
        echo "nodes:"
        echo "- role: control-plane"
        echo "  extraPortMappings:"
        echo "  - containerPort: ${KIND_GATEWAY_NODEPORT}   # gateway NodePort inside the cluster"
        echo "    hostPort: ${KIND_HTTP_PORT}               # http://localhost:${KIND_HTTP_PORT} on your machine"
        echo "    protocol: TCP"
        for _ in $(seq 1 "${KIND_WORKERS}"); do echo "- role: worker"; done
      } >"${CONFIG}"
      IMAGE_ARGS=()
      [[ -n "${KIND_NODE_IMAGE}" ]] && IMAGE_ARGS=(--image "${KIND_NODE_IMAGE}")
      kind create cluster --name "${KIND_CLUSTER_NAME}" --config "${CONFIG}" \
        ${IMAGE_ARGS[@]+"${IMAGE_ARGS[@]}"} --wait 180s
    fi
    kubectl get nodes
    echo "kubectl context is now: $(kubectl config current-context)"
    ;;
  delete)
    if cluster_exists; then
      log "Deleting kind cluster '${KIND_CLUSTER_NAME}'"
      kind delete cluster --name "${KIND_CLUSTER_NAME}"
    else
      echo "kind cluster '${KIND_CLUSTER_NAME}' does not exist."
    fi
    rm -f "${MESH_ENV_FILE}"
    ;;
  *) die "Usage: install/cluster-kind.sh [create|delete]" ;;
esac
