#!/usr/bin/env bash
set -euo pipefail

# Apply the standalone CRD bundle first. `helm upgrade` skips chart crds/ on
# every run after the first one, so keep this explicit and idempotent.
kubectl create -f charts/kubeblocks/crds/kubeblocks_crds.yaml || \
  kubectl replace -f charts/kubeblocks/crds/kubeblocks_crds.yaml

kubectl wait --for=condition=established --timeout=120s \
  -f charts/kubeblocks/crds/kubeblocks_crds.yaml

# Default addons stay on KubeBlocks' own Addon mechanism.  etcd is kept
# because the milvus addon's standalone topology depends on it.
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

wait_addon_settled() {
  local name="$1" gen obs phase
  echo "waiting for addon ${name}"
  for _ in $(seq 1 60); do
    gen="$(kubectl get addon "${name}" -o jsonpath='{.metadata.generation}' 2>/dev/null || true)"
    obs="$(kubectl get addon "${name}" -o jsonpath='{.status.observedGeneration}' 2>/dev/null || true)"
    phase="$(kubectl get addon "${name}" -o jsonpath='{.status.phase}' 2>/dev/null || true)"
    if [[ -n "${gen}" && "${gen}" == "${obs}" && "${phase}" == "Enabled" ]] && \
       ! kubectl -n kb-system get job "install-${name}-addon" >/dev/null 2>&1; then
      return 0
    fi
    sleep 5
  done
  echo "addon ${name} did not settle" >&2
  return 1
}

for name in mongodb postgresql redis apecloud-mysql kafka etcd; do
  wait_addon_settled "${name}"
done

# Trim the ComponentVersions to the embedded service versions by patching
# the official Addon CRs.  The controller re-runs Helm because its install
# job has already been cleaned up.
for name in mongodb postgresql redis kafka etcd; do
  kubectl patch addon "${name}" --type=merge \
    --patch-file "manifests/addon-${name}-patch.yaml"
done

for name in mongodb postgresql redis kafka etcd; do
  wait_addon_settled "${name}"
done

# milvus and clickhouse are not in KubeBlocks' built-in addon list.  Their
# KubeBlocks addon charts are bundled and installed directly with Helm.
helm upgrade --install milvus-addon charts/milvus \
  --namespace kb-system
helm upgrade --install clickhouse-addon charts/clickhouse \
  --namespace kb-system

cp -rf opt/kbcli /usr/bin/
