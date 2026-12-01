#!/usr/bin/env bash
set -euo pipefail

# Download kbcli for the target architecture into the image.  install.sh
# copies it to /usr/bin on the first master, matching the upstream Sealos
# KubeBlocks image behaviour.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ARCH="${1:-amd64}"
VERSION="${VERSION:-v1.0.2}"
[[ "${VERSION}" == v* ]] || VERSION="v${VERSION}"

tmp="$(mktemp -d)"
trap 'rm -rf "${tmp}"' EXIT

curl -fsSL -o "${tmp}/kbcli.tar.gz" \
  "https://github.com/apecloud/kbcli/releases/download/${VERSION}/kbcli-linux-${ARCH}-${VERSION}.tar.gz"
tar -xzf "${tmp}/kbcli.tar.gz" -C "${tmp}" "linux-${ARCH}/kbcli"

mkdir -p "${SCRIPT_DIR}/opt"
install -m 0755 "${tmp}/linux-${ARCH}/kbcli" "${SCRIPT_DIR}/opt/kbcli"
