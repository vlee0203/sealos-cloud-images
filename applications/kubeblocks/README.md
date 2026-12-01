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
| `charts/kubeblocks/` | KubeBlocks helm chart 与 `kubeblocks_crds.yaml` |
| `charts/milvus/` | 裁剪后的 Milvus addon chart（已提交） |
| `charts/clickhouse/` | 裁剪后的 ClickHouse addon chart（已提交） |
| `manifests/addon-*-patch.yaml` | 默认 Addon 的版本裁剪 patch（已提交） |
| `images/shim/kubeblocksImages` | 官方 `kubeblocks-charts` 与 datasafed |
| `images/shim/kubeblocksAddonImages` | 54 个 addon 镜像清单（已提交） |
| `install.sh` | 运行期 CMD：官方安装默认 addon → patch Addon CR → Helm 安装 milvus/clickhouse → 把 kbcli 复制到 `/usr/bin` |
| `prepare.sh` | 构建前准备：按架构下载 kbcli |
| `README.md` | 本文件 |

## 构建

所有 chart、patch 和镜像清单都已经在仓库里准备好，构建时不再裁剪/生成：

1. `prepare.sh` 只按架构下载 kbcli；
2. `sealos build` 按两个 shim 缓存 addon 镜像；
3. `install.sh` 用 KubeBlocks 默认 addon 机制安装 mongodb/postgresql/redis/
   apecloud-mysql/kafka/etcd，再用 Helm 直接安装 milvus/clickhouse，并把
   kbcli 复制到第一台 master 的 `/usr/bin`。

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

默认 addon 继续使用 KubeBlocks 自己的 Addon 机制，官方安装过程中不生成
自定义 Addon CR：

```bash
helm upgrade --install kubeblocks charts/kubeblocks \
  --set addonChartsImage.registry=docker.io \
  --set addonChartsImage.repository=apecloud/kubeblocks-charts \
  --set addonChartsImage.tag=1.0.2 \
  --set-json 'autoInstalledAddons=["mongodb","postgresql","redis","apecloud-mysql","kafka","etcd"]' ...
```

etcd 是 Milvus standalone topology 的依赖，所以保留。

等官方 Addon 变成 `Enabled` 且 `install-<name>-addon` Job 被 controller
清理后，用生成的 merge patch 裁剪版本：

```bash
kubectl patch addon mongodb --type=merge \
  --patch-file manifests/addon-mongodb-patch.yaml
# postgresql/redis/kafka/etcd 同理
```

patch 会改变 Addon 的 generation；由于旧 install Job 已被删除，controller
会重新跑 `helm upgrade --install`，用裁剪后的 values 更新 ComponentVersion。

milvus 和 clickhouse 不在 KubeBlocks 内置 addon 列表里，不走 Addon CR，
直接用 Helm 安装打包好的 chart：

```bash
helm upgrade --install milvus-addon charts/milvus -n kb-system
helm upgrade --install clickhouse-addon charts/clickhouse -n kb-system
```

`charts/milvus/` 和 `charts/clickhouse/` 是已经裁剪好并提交的 chart，
ComponentVersion 不会宣称未内嵌的版本。

内嵌版本：

| addon | 版本 |
| --- | --- |
| mongodb | 5.0.29、6.0.27、7.0.28、8.0.17 |
| postgresql | 14.18.0、15.13.0、16.9.0、17.5.0、18.1.0 |
| redis | 7.4.7、8.4.0 |
| apecloud-mysql | 8.0.30 |
| kafka | 3.9.0（chart 的 `versions.v2` 已删除；`tag.v3_3_2` 指向 3.9.0 的 tag，供 topic/user/quota OpsDefinition 使用） |
| milvus | 2.3.2、2.5.13 |
| clickhouse | 25.9.7（post-rebuild 另用 24.8.3） |
| etcd | 3.5.15、3.6.1（Milvus standalone 依赖） |

Milvus 1.0.2 addon 只声明 2.3.2 和 2.5.13，没有 2.4。

提交的 chart、patch 和 `images/shim/kubeblocksAddonImages` 是同一套裁剪结果，
ComponentVersion 不会出现未内嵌的版本。未列入上表的 addon（mysql、qdrant、
rabbitmq）当前不安装；需要时在 chart 和 patch 里补充对应版本即可。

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
