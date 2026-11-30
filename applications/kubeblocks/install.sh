#!/usr/bin/env bash
set -euo pipefail

# Apply the standalone CRD bundle first. `helm upgrade` skips chart crds/ on
# every run after the first one, so keep this explicit and idempotent.
kubectl create -f charts/kubeblocks/crds/kubeblocks_crds.yaml || \
  kubectl replace -f charts/kubeblocks/crds/kubeblocks_crds.yaml

sleep 2

helm upgrade --install kubeblocks charts/kubeblocks \
  --insecure-skip-tls-verify \
  --namespace kb-system \
  --create-namespace

cp -rf opt/kbcli /usr/bin/
