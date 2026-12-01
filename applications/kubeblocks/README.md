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
| `Dockerfile.charts` | addon charts 数据镜像（`kubeblocks-charts:1.0.2-addons`） |
| `charts/` | KubeBlocks helm chart 与 `kubeblocks_crds.yaml` |
| `addons/` | 官方 charts 镜像之外的 addon CR：`milvus`、`clickhouse` |
| `install.sh` | 运行期 CMD：apply CRD、helm 安装 KubeBlocks、apply 额外 addon、把 kbcli 复制到 `/usr/bin` |
| `prepare.sh` | 构建前准备：下载 kbcli、下载/裁剪/打包 addon chart、生成 addon shim |
| `trim.py` | 裁剪 addon chart 的版本列表 |
| `SHA256SUMS` | 官方 addon chart 校验和 |
| `charts-tgz/` | `prepare.sh` 生成的裁剪后 chart（gitignored） |
| `images/shim/kubeblocksImages` | charts 镜像与 datasafed |
| `images/shim/kubeblocksAddonImages` | `prepare.sh` 生成的 52 个 addon 镜像（gitignored） |
| `README.md` | 本文件 |

## 构建

只有一个应用目录和一个 workflow：

1. `prepare.sh` 下载 addon chart、裁剪版本，生成 `charts-tgz/` 和
   `images/shim/kubeblocksAddonImages`；
2. `Dockerfile.charts` 构建 `kubeblocks-charts:1.0.2-addons`
   （Addon Controller 安装 chart 时用的数据镜像）；
3. `sealos build` 用两个 shim 直接构建 `kubeblocks:v1.0.2`，不再有中间
   `kubeblocks-addons` 镜像。

```bash
VERSION=v1.0.2 bash prepare.sh amd64
docker buildx build -f Dockerfile.charts \
  -t ghcr.io/vlee0203/sealos-cloud-images/kubeblocks-charts:1.0.2-addons \
  --push .
sudo sealos build --isolation=chroot \
  -t ghcr.io/vlee0203/sealos-cloud-images/kubeblocks:v1.0.2-amd64 \
  --platform linux/amd64 -f Kubefile .
```

或 GitHub Actions：`Build KubeBlocks Cluster Image`。workflow 内先构建 charts
镜像，再并行构建 amd64/arm64 集群镜像。

## 运行

```bash
sealos run ghcr.io/vlee0203/sealos-cloud-images/kubeblocks:v1.0.2
```

## Addon 镜像

`prepare.sh` 把裁剪后的 chart 渲染成临时 manifests，提取出 52 个镜像引用到
`images/shim/kubeblocksAddonImages`，`sealos build` 按 shim 直接缓存进
`registry/`。`kubeblocks-charts` 镜像只负责 Addon Controller 安装 chart，
不是 Sealos 集群镜像。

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

`kubeblocks-charts:1.0.2-addons` 里的 chart 也用同一套 `trim.py` 裁剪过，
所以 Addon ComponentVersion 不会出现未内嵌的版本。未列入上表的 addon
（mysql、qdrant、rabbitmq）仍由上游 chart 提供，创建 Cluster 时需外网拉镜像。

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
