#!/usr/bin/env bash
# Build (and optionally push) the three demo image versions.
# Usage: app/build.sh [--push]     IMAGE_REPO=<you>/nginx app/build.sh --push
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"

IMAGE_REPO="${IMAGE_REPO:-jainrohitk/nginx}"
color_of() {  # plain function instead of an associative array: works on macOS bash 3.2
  case "$1" in v1) echo "rgb(106, 90, 205)" ;; v2) echo "rgb(46, 139, 87)" ;; v3) echo "rgb(210, 105, 30)" ;; esac
}

for v in v1 v2 v3; do
  docker build --build-arg VERSION="$v" --build-arg COLOR="$(color_of "$v")" -t "${IMAGE_REPO}:$v" .
  [[ "${1:-}" == "--push" ]] && docker push "${IMAGE_REPO}:$v"
done
echo "Built ${IMAGE_REPO}:{v1,v2,v3}. If you changed IMAGE_REPO, update app/k8s/nginx-v*.yaml."
