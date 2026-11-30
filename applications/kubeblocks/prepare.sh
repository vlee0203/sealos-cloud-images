#!/usr/bin/env bash
set -euo pipefail

ARCH="${1:-amd64}"
VERSION="${VERSION:-v1.0.2}"
[[ "${VERSION}" == v* ]] || VERSION="v${VERSION}"

tmp="$(mktemp -d)"
trap 'rm -rf "${tmp}"' EXIT

mkdir -p opt
curl -fsSL -o "${tmp}/kbcli.tar.gz" \
  "https://github.com/apecloud/kbcli/releases/download/${VERSION}/kbcli-linux-${ARCH}-${VERSION}.tar.gz"
tar -xzf "${tmp}/kbcli.tar.gz" -C "${tmp}" "linux-${ARCH}/kbcli"
install -m 0755 "${tmp}/linux-${ARCH}/kbcli" opt/kbcli
