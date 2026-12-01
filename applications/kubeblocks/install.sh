#!/usr/bin/env bash
set -euo pipefail

# Apply the standalone CRD bundle first. `helm upgrade` skips chart crds/ on
# every run after the first one, so keep this explicit and idempotent.
kubectl create -f charts/kubeblocks/crds/kubeblocks_crds.yaml || \
  kubectl replace -f charts/kubeblocks/crds/kubeblocks_crds.yaml

sleep 2

helm upgrade --install kubeblocks charts/kubeblocks \
  --set addonChartsImage.registry=ghcr.io \
  --set addonChartsImage.repository=vlee0203/sealos-cloud-images/kubeblocks-charts \
  --set addonChartsImage.tag=1.0.2-addons \
  --insecure-skip-tls-verify \
  --namespace kb-system \
  --create-namespace

# Extra addons not shipped in the upstream kubeblocks-charts image.
kubectl apply -f addons/

cp -rf opt/kbcli /usr/bin/
