#!/usr/bin/env bash
set -euo pipefail

# Download the addon chart packages published by the KubeBlocks addon index
# (apecloud/block-index). These are the same artifacts KubeBlocks installs
# from, so there is no need to rebuild the charts from source.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BASE_URL="${ADDON_CHARTS_BASE_URL:-https://jihulab.com/api/v4/projects/150246/packages/helm/stable/charts}"

mkdir -p "${SCRIPT_DIR}/charts"

for name in milvus-1.0.2 clickhouse-1.0.2; do
  echo "downloading ${name}.tgz"
  curl -fsSL --retry 3 --retry-delay 2 \
    -o "${SCRIPT_DIR}/charts/${name}.tgz" \
    "${BASE_URL}/${name}.tgz"
done

(cd "${SCRIPT_DIR}/charts" && sha256sum -c ../SHA256SUMS)
ls -lh "${SCRIPT_DIR}/charts"
