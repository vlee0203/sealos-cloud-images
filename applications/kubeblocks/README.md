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
| `install.sh` | 运行期 CMD：安装 KubeBlocks 默认 addon，再用 Helm 安装 milvus/clickhouse |
| `prepare.sh` | 构建前准备：下载 kbcli、裁剪 chart、生成 milvus/clickhouse chart 目录和 addon shim |
| `trim.py` | 裁剪 addon chart 的版本列表 |
| `SHA256SUMS` | 官方 addon chart 校验和 |
| `charts-addons/` | `prepare.sh` 生成的 milvus/clickhouse chart（gitignored） |
| `images/shim/kubeblocksImages` | 官方 `kubeblocks-charts` 与 datasafed |
| `images/shim/kubeblocksAddonImages` | `prepare.sh` 生成的 52 个 addon 镜像（gitignored） |
| `README.md` | 本文件 |

## 构建

只有一个应用目录、一个 workflow、一个集群镜像：

1. `prepare.sh` 下载 addon chart、裁剪版本，把 milvus/clickhouse 的 chart
   放到 `charts-addons/`，并生成 `images/shim/kubeblocksAddonImages`；
2. `sealos build` 按两个 shim 缓存 addon 镜像；
3. `install.sh` 用 KubeBlocks 默认 addon 机制安装 mongodb/postgresql/redis/
   apecloud-mysql/kafka/etcd，再用 Helm 直接安装 milvus/clickhouse。

不需要 `kubeblocks-addons` 中间镜像；`kubeblocks-charts` 直接使用官方
`docker.io/apecloud/kubeblocks-charts:1.0.2`，不再自己构建。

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

默认 addon 继续使用 KubeBlocks 自己的 Addon 机制：

```bash
helm upgrade --install kubeblocks charts/kubeblocks \
  --set addonChartsImage.registry=docker.io \
  --set addonChartsImage.repository=apecloud/kubeblocks-charts \
  --set addonChartsImage.tag=1.0.2 \
  --set-json 'autoInstalledAddons=["mongodb","postgresql","redis","apecloud-mysql","kafka","etcd"]' ...
```

milvus 和 clickhouse 不在 KubeBlocks 内置 addon 列表里，不走 Addon CR，
直接用 Helm 安装打包好的 chart：

```bash
helm upgrade --install milvus-addon charts-addons/milvus -n kb-system
helm upgrade --install clickhouse-addon charts-addons/clickhouse -n kb-system
```

`charts-addons/` 里的 chart 已经用 `trim.py` 裁剪过版本，所以
ComponentVersion 不会宣称未内嵌的版本。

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
