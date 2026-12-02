#!/usr/bin/env bash
set -euo pipefail

# OpenEBS 4.6.2 umbrella，只启用 local LVM 引擎（lvm-localpv 1.10.1）。
# 节点选择、tolerations、ALLOWED_TOPOLOGIES 都在 charts/openebs.values.yaml 中，
# 不依赖安装后的 kubectl patch。
NAMESPACE="${NAMESPACE:-openebs}"
RELEASE="${NAME:-openebs}"

kubectl create namespace "${NAMESPACE}" --dry-run=client -o yaml | kubectl apply -f -

helm upgrade --install "${RELEASE}" charts/openebs \
  -n "${NAMESPACE}" \
  -f charts/openebs.values.yaml \
  --wait --timeout 10m

kubectl apply -f manifests/openebs-lvmpv-sc.yaml
