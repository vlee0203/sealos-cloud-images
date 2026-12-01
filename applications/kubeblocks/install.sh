#!/usr/bin/env bash
set -euo pipefail

# Apply the standalone CRD bundle first. `helm upgrade` skips chart crds/ on
# every run after the first one, so keep this explicit and idempotent.
kubectl create -f charts/kubeblocks/crds/kubeblocks_crds.yaml || \
  kubectl replace -f charts/kubeblocks/crds/kubeblocks_crds.yaml

kubectl wait --for=condition=established --timeout=120s \
  -f charts/kubeblocks/crds/kubeblocks_crds.yaml

helm upgrade --install kubeblocks charts/kubeblocks \
  --set-json 'autoInstalledAddons=[]' \
  --insecure-skip-tls-verify \
  --namespace kb-system \
  --create-namespace

kubectl -n kb-system wait --for=condition=Available \
  deployment/kubeblocks --timeout=300s

# Addon charts are rendered and version-trimmed at build time.  Apply their
# ClusterDefinition/ComponentVersion resources directly instead of relying on
# Addon CRs and a separate charts image.  Server-side apply avoids the
# last-applied-configuration annotation limit (redis-cluster-scripts-template
# is larger than 256KiB).
kubectl apply --server-side --force-conflicts -n kb-system -f addons-rendered/

cp -rf opt/kbcli /usr/bin/
