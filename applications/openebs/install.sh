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

# StorageClass 的 parameters 不可原地修改（K8s 校验），升级时若 SC 定义
# 变了（例如 xfs -> ext4），先删除再重建。已有 PV/PVC 不受影响。
if ! sc_out="$(kubectl apply -f manifests/openebs-lvmpv-sc.yaml 2>&1)"; then
  echo "${sc_out}"
  case "${sc_out}" in
    *"updates to parameters are forbidden"*)
      echo "StorageClass parameters changed; recreating openebs-lvmpv"
      kubectl delete storageclass openebs-lvmpv --ignore-not-found
      kubectl apply -f manifests/openebs-lvmpv-sc.yaml
      ;;
    *)
      exit 1
      ;;
  esac
fi
