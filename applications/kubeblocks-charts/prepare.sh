#!/usr/bin/env bash
set -euo pipefail

# Download the addon charts published by the KubeBlocks addon index
# (apecloud/block-index), trim their service versions to the set embedded
# in the KubeBlocks cluster image, and package them into charts/.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BASE_URL="${ADDON_CHARTS_BASE_URL:-https://jihulab.com/api/v4/projects/150246/packages/helm/stable/charts}"
CHARTS="mongodb:1.0.2 postgresql:1.0.2 redis:1.0.2 apecloud-mysql:1.0.1 kafka:1.0.2 milvus:1.0.2 clickhouse:1.0.2 etcd:1.0.2"
TRIMMED="mongodb postgresql redis kafka etcd clickhouse"
TRIM_SCRIPT="${SCRIPT_DIR}/../kubeblocks-addons/trim.py"

python3 -c 'import yaml' 2>/dev/null || pip3 install --quiet pyyaml

tmp="$(mktemp -d)"
trap 'rm -rf "${tmp}"' EXIT

for spec in ${CHARTS}; do
  name="${spec%%:*}"
  version="${spec##*:}"
  curl -fsSL --retry 3 --retry-delay 2 \
    -o "${tmp}/${name}-${version}.tgz" \
    "${BASE_URL}/${name}-${version}.tgz"
done

(cd "${tmp}" && sha256sum -c "${SCRIPT_DIR}/SHA256SUMS")

rm -rf "${SCRIPT_DIR}/charts"
mkdir -p "${SCRIPT_DIR}/charts"

for spec in ${CHARTS}; do
  name="${spec%%:*}"
  version="${spec##*:}"
  tar xzf "${tmp}/${name}-${version}.tgz" -C "${tmp}"

  if [[ " ${TRIMMED} " == *" ${name} "* ]]; then
    python3 "${TRIM_SCRIPT}" \
      "${name}" "${tmp}/${name}/values.yaml" "${tmp}/${name}/values.yaml"
  fi

  helm package "${tmp}/${name}" --destination "${SCRIPT_DIR}/charts"
done

ls -lh "${SCRIPT_DIR}/charts"
