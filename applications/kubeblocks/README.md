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
| `addons/` | 官方 charts 镜像之外的 addon CR：`milvus`、`clickhouse` |
| `install.sh` | 运行期 CMD：apply CRD、helm 安装 KubeBlocks、apply 额外 addon、把 kbcli 复制到 `/usr/bin` |
| `prepare.sh` | 构建前准备：按架构下载对应版本的 kbcli |
| `images/shim/kubeblocksImages` | 构建时需要额外拉取的镜像 |
| `README.md` | 本文件 |

## 构建

先构建 addon charts 镜像（见 `applications/kubeblocks-charts/`），
`images/shim/kubeblocksImages` 会引用它：

```text
ghcr.io/vlee0203/sealos-cloud-images/kubeblocks-charts:1.0.2-addons
```

然后再构建 KubeBlocks 集群镜像：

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

## 额外 addon

官方 `kubeblocks-charts:1.0.2` 只包含 9 个内置 addon，不包含 milvus 和
clickhouse。`applications/kubeblocks-charts/` 把它们追加到
`kubeblocks-charts:1.0.2-addons`，`install.sh` 通过
`--set addonChartsImage.*` 让核心 addon 和额外 addon 都使用这个镜像。

`addons/` 下的 Addon CR 在 helm 安装后 apply，`autoInstall: true` 会立即安装
对应的 ClusterDefinition/ComponentVersion（不会创建数据库实例）。

milvus/clickhouse 的 chart 直接使用 `apecloud/block-index` 发布的官方 tgz，
不从源码重新打包。

数据库实例镜像已加入 `images/shim/kubeblocksImages`，构建时嵌入 KubeBlocks
集群镜像，创建 Cluster 不再需要外网：

- Milvus 2.3.2、2.5.13、operator、minio、os-shell、milvus-backup
- ClickHouse 25.9.7（Addon 通过 `installValues` 只保留该版本）、
  post-rebuild 用的 24.8.3、backup、bash-busybox
- Milvus standalone 依赖的 etcd 3.5.6、3.5.15、3.6.1

`sealos build` 会自动扫描构建上下文里的 YAML 并缓存镜像（KubeBlocks operator、
tools、dataprotection 就是这样被缓存的），但 addon chart 是 tgz，里面的
ComponentVersion 在 Addon 安装时才渲染，扫描不到，所以这些镜像显式列在 shim 里。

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
