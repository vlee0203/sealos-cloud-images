# kubeblocks

Sealos Cloud 的数据库 operator，安装 KubeBlocks 1.0.2。

| | |
| --- | --- |
| chart | `apecloud/helm-charts` 的 `kubeblocks`，版本 1.0.2，提交在 `charts/` |
| 镜像 | `ghcr.io/vlee0203/sealos-cloud-images/kubeblocks:v1.0.2` |
| 命名空间 | `kb-system` |

| 文件 | |
| --- | --- |
| `Kubefile` | 集群镜像构建文件 |
| `charts/` | KubeBlocks helm chart 与 `kubeblocks_crds.yaml` |
| `install.sh` | 运行期 CMD：apply CRD、helm 安装 KubeBlocks、apply 渲染好的 addon 资源、把 kbcli 复制到 `/usr/bin` |
| `prepare.sh` | 构建前准备：下载 kbcli、下载/裁剪 addon chart、渲染 addon 资源、生成 addon shim |
| `trim.py` | 裁剪 addon chart 的版本列表 |
| `SHA256SUMS` | 官方 addon chart 校验和 |
| `addons-rendered/` | `prepare.sh` 生成的 addon 资源（gitignored） |
| `images/shim/kubeblocksImages` | 构建时需要额外拉取的镜像（datasafed） |
| `images/shim/kubeblocksAddonImages` | `prepare.sh` 生成的 52 个 addon 镜像（gitignored） |
| `README.md` | 本文件 |

## 构建

只有一个应用目录、一个 workflow、一个集群镜像：

1. `prepare.sh` 下载 addon chart、裁剪版本，渲染到 `addons-rendered/`，
   并生成 `images/shim/kubeblocksAddonImages`；
2. `sealos build` 按两个 shim 直接缓存 52 个 addon 镜像；
3. `install.sh` 在安装 KubeBlocks 后直接 `kubectl apply` 渲染好的
   ClusterDefinition/ComponentVersion 等资源。

不需要 `kubeblocks-addons` 中间镜像，也不需要 `kubeblocks-charts` 数据镜像。

```bash
VERSION=v1.0.2 bash prepare.sh amd64
sudo sealos build --isolation=chroot \
  -t ghcr.io/vlee0203/sealos-cloud-images/kubeblocks:v1.0.2-amd64 \
  --platform linux/amd64 -f Kubefile .
```

或 GitHub Actions：`Build KubeBlocks Cluster Image`，amd64/arm64 并行。

## 运行

```bash
sealos run ghcr.io/vlee0203/sealos-cloud-images/kubeblocks:v1.0.2
```

## Addon 部署方式

不再使用 KubeBlocks 的 `Addon` CR + charts 镜像。`prepare.sh` 在构建时把
addon chart 渲染成资源清单，`install.sh` 直接 apply：

```bash
helm upgrade --install kubeblocks charts/kubeblocks \
  --set-json 'autoInstalledAddons=[]' ...
kubectl apply -n kb-system -f addons-rendered/
```

对比：

- 少一个 `kubeblocks-charts` 镜像和 charts 安装 job；
- `kubeblocks` 镜像里直接带 ClusterDefinition/ComponentVersion，离线可用；
- 代价是 `kbcli addon list` 不会把这些 addon 显示为 Addon，升级走
  `kubectl apply`，不再由 Addon controller 管理 Helm release。

如果目标集群之前部署过 Addon CR 版本，先删掉旧 Addon CR 再升级，避免
Addon controller 和直接 apply 的资源并存：

```bash
kubectl -n kb-system delete addon --all
```

内嵌版本：

| addon | 版本 |
| --- | --- |
| mongodb | 5.0.29、6.0.27、7.0.28、8.0.17 |
| postgresql | 14.18.0、15.13.0、16.9.0 |
| redis | 7.4.7、8.4.0 |
| apecloud-mysql | 8.0.30 |
| kafka | 3.9.0 |
| milvus | 2.3.2、2.5.13 |
| clickhouse | 25.9.7（post-rebuild 另用 24.8.3） |
| etcd | 3.5.15、3.6.1（Milvus standalone 依赖） |

Milvus 1.0.2 addon 只声明 2.3.2 和 2.5.13，没有 2.4。

渲染用的 chart 和 shim 都由同一套 `trim.py` 裁剪，ComponentVersion 不会出现
未内嵌的版本。未列入上表的 addon（mysql、qdrant、rabbitmq）当前不安装；
需要时在 `prepare.sh` 的 `CHARTS` 里加上对应 chart 和版本即可。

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
