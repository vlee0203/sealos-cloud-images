# kubeblocks-addons

KubeBlocks addon 镜像，负责把 addon 的数据库镜像缓存进 `registry/`。
最终 KubeBlocks 集群镜像用 `COPY --from` 合并这个镜像，和
`labring/sealos` 的 `deploy/base/kubeblocks` 做法一致。

## 包含的 addon 与版本

每个大版本保留最新一个小版本：

| addon | 保留版本 |
| --- | --- |
| mongodb | 5.0.29、6.0.27、7.0.28、8.0.17 |
| postgresql | 14.18.0、15.13.0、16.9.0 |
| redis | 7.4.7、8.4.0 |
| apecloud-mysql | 8.0.30 |
| kafka | 3.9.0 |
| milvus | 2.3.2、2.5.13 |
| clickhouse | 25.9.7（post-rebuild 另用 24.8.3） |
| etcd | 3.5.15、3.6.1（Milvus standalone 依赖） |

Milvus 1.0.2 addon 的 ComponentVersion 只声明 2.3.2 和 2.5.13，没有 2.4。

## 原理

`prepare.sh` 下载官方 addon chart，用 `trim.py` 裁剪 `values.yaml` 里的版本列表，
再用 `helm template` 渲染成临时的 `manifests/*.yaml`。

注意 `sealos build` 的镜像扫描是逐行找 `image:`（源码在
`lifecycle/pkg/sreg/buildimage/manifests/utils.go` 的 `parseImageRefFromLine`），
不会识别 ComponentVersion 里的 `images:` map。所以 `prepare.sh` 会从渲染结果
提取 52 个镜像到 `images/shim/kubeblocksAddonImages`，让 `sealos build`
按 shim 缓存；同时校验保留版本存在、被裁掉的版本不存在，版本漂移会在构建前失败。

渲染出的 manifests 只用于生成 shim，生成后立即删除，不进入镜像，也避免
`sealos build` 对 `image: ...:$(IMAGE_TAG)` 占位符报解析错误。

最终 `applications/kubeblocks/Kubefile`：

```dockerfile
COPY --from=ghcr.io/vlee0203/sealos-cloud-images/kubeblocks-addons:v1.0.2 . .
```

即把这里的 `registry/` 合并进 KubeBlocks 集群镜像。

## 构建

先构建 `kubeblocks-charts:1.0.2-addons`（Addon Controller 用），再构建本镜像：

```bash
sealos build --isolation=chroot \
  -t ghcr.io/vlee0203/sealos-cloud-images/kubeblocks-addons:v1.0.2 \
  --platform linux/amd64 -f Kubefile .
```

或 GitHub Actions：`Build Component Cluster Image`，component=kubeblocks-addons。
