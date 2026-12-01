#!/usr/bin/env bash
set -euo pipefail

# Download KubeBlocks addon charts, trim them to the service versions that
# Sealos Cloud supports, and render the trimmed charts to manifests.
#
# `sealos build` scans the rendered YAML and caches every referenced image
# into registry/.  The final KubeBlocks image merges this registry with
# `COPY --from`, following the upstream Sealos KubeBlocks recipe.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BASE_URL="${ADDON_CHARTS_BASE_URL:-https://jihulab.com/api/v4/projects/150246/packages/helm/stable/charts}"
CHARTS="mongodb:1.0.2 postgresql:1.0.2 redis:1.0.2 apecloud-mysql:1.0.1 kafka:1.0.2 milvus:1.0.2 clickhouse:1.0.2 etcd:1.0.2"
TRIMMED="mongodb postgresql redis kafka etcd clickhouse"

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

rm -rf "${SCRIPT_DIR}/manifests"
mkdir -p "${SCRIPT_DIR}/manifests"

for spec in ${CHARTS}; do
  name="${spec%%:*}"
  version="${spec##*:}"
  tar xzf "${tmp}/${name}-${version}.tgz" -C "${tmp}"

  values_args=()
  if [[ " ${TRIMMED} " == *" ${name} "* ]]; then
    python3 "${SCRIPT_DIR}/trim.py" \
      "${name}" "${tmp}/${name}/values.yaml" "${tmp}/${name}-values.yaml"
    values_args=(-f "${tmp}/${name}-values.yaml")
  fi

  helm template "${name}" "${tmp}/${name}" \
    "${values_args[@]}" \
    --namespace kb-system > "${SCRIPT_DIR}/manifests/${name}.yaml"
done

ls -lh "${SCRIPT_DIR}/manifests"

# ComponentVersion keeps its images in an `images:` map, which sealos build
# does not scan.  Generate an explicit shim so every selected image is
# cached into registry/.
python3 - "${SCRIPT_DIR}/manifests" "${SCRIPT_DIR}/images/shim/kubeblocksAddonImages" <<'PY'
import glob
import os
import re
import sys

src, dst = sys.argv[1], sys.argv[2]
pattern = re.compile(
    r"((?:docker\.io|apecloud-registry[^/\s]+)/[A-Za-z0-9._/-]+:[A-Za-z0-9._-]+)"
)
refs = set()
for path in glob.glob(os.path.join(src, "*.yaml")):
    with open(path, errors="ignore") as f:
        refs.update(pattern.findall(f.read()))

os.makedirs(os.path.dirname(dst), exist_ok=True)
with open(dst, "w") as f:
    for ref in sorted(refs):
        f.write(ref + "\n")
print(f"wrote {len(refs)} images to {dst}")
PY

