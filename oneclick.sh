#!/usr/bin/env bash
# One command: (create a cluster,) install Istio, add observability, deploy the demo app.
# Usage: ./oneclick.sh <kind|istioctl|helm|aks> [sidecar|ambient] [--no-addons]
#   ./oneclick.sh kind ambient     # NEW to Istio? Local cluster on your laptop, nothing else needed
#   ./oneclick.sh helm ambient     # existing cluster (current kubectl context)
#   ./oneclick.sh istioctl         # existing cluster, quickest install
#   ./oneclick.sh aks              # creates an AKS cluster with the managed Istio add-on
# kind uses istioctl by default; set INSTALLER=helm to use Helm instead.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"

METHOD="${1:-}"
MODE="${2:-sidecar}"
ADDONS=true
for arg in "$@"; do [[ "${arg}" == "--no-addons" ]] && ADDONS=false; done
[[ "${MODE}" == "--no-addons" ]] && MODE="sidecar"
[[ "${MODE}" =~ ^(sidecar|ambient)$ ]] || { echo "Mode must be 'sidecar' or 'ambient'." >&2; exit 1; }

CLEANUP="install/uninstall.sh"
case "${METHOD}" in
  kind)
    INSTALLER="${INSTALLER:-istioctl}"
    install/cluster-kind.sh create
    "install/${INSTALLER}.sh" "${MODE}"
    CLEANUP="install/cluster-kind.sh delete     # deletes the whole local cluster"
    ;;
  istioctl|helm) "install/${METHOD}.sh" "${MODE}" ;;
  aks)
    [[ "${MODE}" == "sidecar" ]] || { echo "AKS add-on supports sidecar mode only." >&2; exit 1; }
    install/aks.sh
    CLEANUP="install/uninstall.sh  (then: az group delete -n <resource-group> to stop all costs)"
    ;;
  *) sed -n '2,8p' "$0"; exit 1 ;;
esac

if [[ "${ADDONS}" == true && "${METHOD}" != "aks" ]]; then
  install/addons.sh
fi
app/deploy.sh

cat <<EOF

Done. Next steps:
  scripts/try.sh traffic              # see the 30/30/40 canary split
  features/apply.sh list              # explore mTLS, authz, fault injection...
  scripts/try.sh dashboard            # Kiali: Graph > namespace demo > Versioned app graph
  ${CLEANUP}
EOF
