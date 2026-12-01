#!/usr/bin/env bash
set -euo pipefail

# Build-time preparation for the KubeBlocks cluster image.
#
# - KubeBlocks' own addon mechanism stays in use for the default addons
#   (mongodb/postgresql/redis/apecloud-mysql/kafka/etcd).
# - milvus and clickhouse are not part of KubeBlocks' built-in addon list.
#   Their addon charts are bundled in charts-addons/ and installed directly
#   with `helm upgrade --install` by install.sh.
# - All selected addon database images are written to
#   images/shim/kubeblocksAddonImages so sealos build caches them.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ARCH="${1:-amd64}"
VERSION="${VERSION:-v1.0.2}"
[[ "${VERSION}" == v* ]] || VERSION="v${VERSION}"

BASE_URL="${ADDON_CHARTS_BASE_URL:-https://jihulab.com/api/v4/projects/150246/packages/helm/stable/charts}"
CHARTS="mongodb:1.0.2 postgresql:1.0.2 redis:1.0.2 apecloud-mysql:1.0.1 kafka:1.0.2 milvus:1.0.2 clickhouse:1.0.2 etcd:1.0.2"
TRIMMED="mongodb postgresql redis kafka etcd clickhouse"
EXTRA="milvus clickhouse"

tmp_kbcli="$(mktemp -d)"
curl -fsSL -o "${tmp_kbcli}/kbcli.tar.gz" \
  "https://github.com/apecloud/kbcli/releases/download/${VERSION}/kbcli-linux-${ARCH}-${VERSION}.tar.gz"
tar -xzf "${tmp_kbcli}/kbcli.tar.gz" -C "${tmp_kbcli}" "linux-${ARCH}/kbcli"
mkdir -p "${SCRIPT_DIR}/opt"
install -m 0755 "${tmp_kbcli}/linux-${ARCH}/kbcli" "${SCRIPT_DIR}/opt/kbcli"
rm -rf "${tmp_kbcli}"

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

rm -rf "${SCRIPT_DIR}/charts-addons"
mkdir -p "${SCRIPT_DIR}/charts-addons" "${tmp}/render"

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

  if [[ " ${EXTRA} " == *" ${name} "* ]]; then
    cp -r "${tmp}/${name}" "${SCRIPT_DIR}/charts-addons/${name}"
    if [[ ${#values_args[@]} -gt 0 ]]; then
      cp "${tmp}/${name}-values.yaml" "${SCRIPT_DIR}/charts-addons/${name}/values.yaml"
    fi
  fi

  helm template "${name}" "${tmp}/${name}" \
    "${values_args[@]}" \
    --namespace kb-system > "${tmp}/render/${name}.yaml"
done

python3 - "${tmp}/render" "${SCRIPT_DIR}/images/shim/kubeblocksAddonImages" <<'PY'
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

expected = [
    "percona-server-mongodb:5.0.29-multi",
    "percona-server-mongodb:6.0.27",
    "percona-server-mongodb:7.0.28",
    "percona-server-mongodb:8.0.17",
    "spilo:14.18",
    "spilo:15.13",
    "spilo:16.9",
    "redis:8.4.0",
    "redis-stack-server:7.4.0-v8",
    "apecloud-mysql-server:8.0.30",
    "kafka:3.9.0",
    "milvus:v2.3.2",
    "milvus:v2.5.13",
    "clickhouse:25.9.7",
    "etcd:v3.5.15",
    "etcd:v3.6.1",
]
forbidden = [
    "percona-server-mongodb:4.4",
    "spilo:12.",
    "spilo:17.",
    "spilo:18.",
    "redis:5.",
    "redis:6.",
    "kafka:2.",
    "kafka:3.3",
    "etcd:v3.5.6",
    "clickhouse:25.4",
]

missing = [x for x in expected if not any(x in r for r in refs)]
unexpected = [x for x in forbidden if any(x in r for r in refs)]
if missing or unexpected:
    sys.exit(f"addon image check failed: missing={missing} unexpected={unexpected}")

print(f"wrote {len(refs)} images to {dst}")
PY

ls -lh "${SCRIPT_DIR}/charts-addons"
