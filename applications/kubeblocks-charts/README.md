# kubeblocks-charts

KubeBlocks 1.0.2 的 addon chart 镜像，在官方
`apecloud/kubeblocks-charts:1.0.2` 基础上追加 Sealos Cloud 需要的额外 addon：

| addon | chart 版本 | 来源 |
| --- | --- | --- |
| milvus | 1.0.2 | `apecloud/block-index` 索引里的官方 chart 包 |
| clickhouse | 1.0.2 | `apecloud/block-index` 索引里的官方 chart 包 |

官方镜像只包含 KubeBlocks 内置的 9 个 addon（apecloud-mysql、etcd、kafka、
mongodb、mysql、postgresql、qdrant、rabbitmq、redis）。milvus 和 clickhouse
需要在这里额外打包。

官方 chart 包直接下载，不从源码打包：

```text
https://jihulab.com/api/v4/projects/150246/packages/helm/stable/charts/milvus-1.0.2.tgz
https://jihulab.com/api/v4/projects/150246/packages/helm/stable/charts/clickhouse-1.0.2.tgz
```

`SHA256SUMS` 固定了这两个包的校验和。

| 文件 | |
| --- | --- |
| `Dockerfile` | 基于官方 charts 镜像追加 `/charts/*.tgz` |
| `prepare.sh` | 下载官方 chart 包并校验 |
| `SHA256SUMS` | chart 包校验和 |
| `README.md` | 本文件 |

## 构建

```bash
bash prepare.sh
docker build -t ghcr.io/vlee0203/sealos-cloud-images/kubeblocks-charts:1.0.2-addons .
docker push ghcr.io/vlee0203/sealos-cloud-images/kubeblocks-charts:1.0.2-addons
```

或 GitHub Actions：`Build KubeBlocks Addon Charts Image`。

## 使用

`applications/kubeblocks/install.sh` 通过 `--set addonChartsImage.*` 指向这个镜像，
`applications/kubeblocks/addons/` 下的 Addon CR 使用同一个 `chartsImage`。
镜像也被 `applications/kubeblocks/images/shim/kubeblocksImages` 打进 KubeBlocks
集群镜像，离线节点无需访问 ghcr.io。

Milvus/ClickHouse 的数据库镜像也已加入 KubeBlocks 集群镜像的 shim，创建
Cluster 时不需要再从外网拉取。
