#!/usr/bin/env bash
set -euo pipefail

# Apply the standalone CRD bundle first. `helm upgrade` skips chart crds/ on
# every run after the first one, so keep this explicit and idempotent.
kubectl create -f charts/kubeblocks/crds/kubeblocks_crds.yaml || \
  kubectl replace -f charts/kubeblocks/crds/kubeblocks_crds.yaml

kubectl wait --for=condition=established --timeout=120s \
  -f charts/kubeblocks/crds/kubeblocks_crds.yaml

# Default addons stay on KubeBlocks' own addon mechanism.
helm upgrade --install kubeblocks charts/kubeblocks \
  --set addonChartsImage.registry=docker.io \
  --set addonChartsImage.repository=apecloud/kubeblocks-charts \
  --set addonChartsImage.tag=1.0.2 \
  --set-json 'autoInstalledAddons=["mongodb","postgresql","redis","apecloud-mysql","kafka","etcd"]' \
  --insecure-skip-tls-verify \
  --namespace kb-system \
  --create-namespace

kubectl -n kb-system wait --for=condition=Available \
  deployment/kubeblocks --timeout=300s

# milvus and clickhouse are not in KubeBlocks' built-in addon list.  Their
# KubeBlocks addon charts are bundled and installed directly with Helm.
helm upgrade --install milvus-addon charts-addons/milvus \
  --namespace kb-system
helm upgrade --install clickhouse-addon charts-addons/clickhouse \
  --namespace kb-system

cp -rf opt/kbcli /usr/bin/
