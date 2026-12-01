# kubeblocks-charts

KubeBlocks 1.0.2 的 addon chart 镜像，在官方
`apecloud/kubeblocks-charts:1.0.2` 基础上追加 Sealos Cloud 需要的额外 addon：

| addon | chart 版本 |
| --- | --- |
| mongodb | 1.0.2（裁剪到 5.0.29 / 6.0.27 / 7.0.28 / 8.0.17） |
| postgresql | 1.0.2（裁剪到 14.18.0 / 15.13.0 / 16.9.0） |
| redis | 1.0.2（裁剪到 7.4.7 / 8.4.0） |
| apecloud-mysql | 1.0.1 |
| kafka | 1.0.2（裁剪到 3.9.0） |
| milvus | 1.0.2（2.3.2 / 2.5.13） |
| clickhouse | 1.0.2（裁剪到 25.9.7） |
| etcd | 1.0.2（裁剪到 3.5.15 / 3.6.1） |

官方 `kubeblocks-charts:1.0.2` 只包含 KubeBlocks 内置的 9 个 addon。
这里用 `trim.py` 把版本列表裁到集群镜像实际内嵌的版本，再重新打包，
避免 Addon ComponentVersion 宣称一个离线拉不到的版本。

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
