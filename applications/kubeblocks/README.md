# kubeblocks

Sealos Cloud 的数据库 operator，安装 KubeBlocks 1.0.2。

| | |
| --- | --- |
| chart | `apecloud/helm-charts` 的 `kubeblocks`，版本 1.0.2，提交在 `charts/` |
| 镜像 | `ghcr.io/vlee0203/sealos-cloud-images/kubeblocks:v1.0.2` |
| 命名空间 | `kb-system` |

| 文件 | |
| --- | --- |
| `Kubefile` | 镜像构建文件 |
| `charts/` | KubeBlocks helm chart 与 `kubeblocks_crds.yaml` |
| `install.sh` | 运行期 CMD：apply CRD、helm 安装 KubeBlocks、把 kbcli 复制到 `/usr/bin` |
| `prepare.sh` | 构建前准备：按架构下载对应版本的 kbcli |
| `images/shim/kubeblocksImages` | 构建时需要额外拉取的镜像 |
| `README.md` | 本文件 |

## 构建

```bash
VERSION=v1.0.2 bash prepare.sh amd64
sudo sealos build --isolation=chroot \
  -t ghcr.io/vlee0203/sealos-cloud-images/kubeblocks:v1.0.2-amd64 \
  --platform linux/amd64 -f Kubefile .
```

或 GitHub Actions：`Build Component Cluster Image`，component=kubeblocks，version=v1.0.2。

## 运行

```bash
sealos run ghcr.io/vlee0203/sealos-cloud-images/kubeblocks:v1.0.2
```

## Snapshot 前置条件

KubeBlocks 1.0.2 的 DataProtection 需要 Snapshot Controller。当前 Sealos Cloud 的
openebs 镜像（lvm-localpv 1.4.0）已经在 lvm-localpv controller StatefulSet 内运行
`snapshot-controller` 和 `csi-snapshotter`，并安装了 VolumeSnapshot CRD。

装 KubeBlocks 前先确认：

```bash
kubectl get crd volumesnapshotclasses.snapshot.storage.k8s.io
kubectl -n openebs get pods -l app=openebs-lvm-controller
```

如果目标集群没有 Snapshot Controller，按 KubeBlocks 官方文档先安装
`piraeus-charts/snapshot-controller`。

openebs 自带的是 external-snapshotter v6.2.2；KubeBlocks 1.0.2 文档示例是 v8.2.0。
`snapshot.storage.k8s.io/v1` API 稳定，但备份/恢复要用实际集群验证。

## 1.0.2 的调度变化

1.0.2 的 chart 不再有 `dataPlane.affinity` / `dataPlane.tolerations`，也不会渲染
`DATA_PLANE_*` 到 `kubeblocks-manager-config`。数据面调度改为 Cluster/Component 的
`schedulingPolicy`，需要 dbprovider 侧同步适配。
