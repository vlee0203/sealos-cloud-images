# openebs

Sealos Cloud 的基础设施存储组件。使用 **OpenEBS 4.6.2** umbrella，
只启用 `engines.local.lvm`，内置 **lvm-localpv 1.10.1**。

> **版本命名**
>
> `4.6.2` 是 OpenEBS umbrella 版本；`1.10.1` 是其中的 lvm-localpv
> 组件版本。`sealos/openebs:v3.10.0` 是旧 umbrella（内部 lvm-localpv
> 1.4.0），本应用直接替换为 4.6.2。

| | |
| --- | --- |
| chart | `openebs/openebs` 4.6.2，提交在 `charts/openebs/` |
| LVM 组件 | `lvm-localpv` 1.10.1 |
| 驱动镜像 | `docker.io/openebs/lvm-driver:1.10.1` |
| 镜像 | `ghcr.io/vlee0203/sealos-cloud-images/openebs:v4.6.2` |
| 命名空间 | `openebs` |
| Helm release | `openebs` |
| node DaemonSet | `openebs-lvm-localpv-node` |
| StorageClass | `openebs-lvmpv`（由 `manifests/` 安装） |

| 文件 | |
| --- | --- |
| `Kubefile` | 镜像构建文件 |
| `charts/openebs/` | OpenEBS 4.6.2 umbrella chart（含全部依赖 chart） |
| `charts/openebs.values.yaml` | 只启用 LVM，关闭 zfs/rawfile/hostpath/mayastor/loki/alloy；`sealos build` 也读这个文件 |
| `manifests/openebs-lvmpv-sc.yaml` | 默认 thin LVM StorageClass |
| `install.sh` | 运行期 CMD：建 namespace、helm upgrade --install、apply SC |
| `images/shim/openebsImages` | 启用组件所需的 6 个镜像 |
| `README.md` | 本文件 |

## 构建

```bash
sudo sealos build --isolation=chroot \
  -t ghcr.io/vlee0203/sealos-cloud-images/openebs:v4.6.2-amd64 \
  --platform linux/amd64 -f Kubefile .
```

GitHub Actions：`Build Component Cluster Image`，component=`openebs`，version=`v4.6.2`。

## 运行

```bash
sealos run ghcr.io/vlee0203/sealos-cloud-images/openebs:v4.6.2
```

前置条件：

- 节点已安装 lvm2 utils；
- 已提前建好 data VG（本方案为 `lvmvg`）；
- LVM 节点已打 `openebs.io/lvmvg=lvmvg` 标签；
- 不需要手工建 thin pool，OpenEBS 在首个 thin PVC 时自动创建；
- `dm-snapshot` 只有创建 thick 快照时才需要（SnapshotClass 带 `snapSize`，
  或对 thick 卷做快照）；thin 卷的默认快照是 thin snapshot，只依赖
  `dm_thin_pool`。

## values 的关键点

- `engines.local.lvm.enabled=true`，其余 engines 全部 `false`；
- `loki.enabled=false`、`alloy.enabled=false`、`preUpgradeHook.enabled=false`；
- `lvm-localpv.storageCapacity=true`：1.10.1 使用 thin pool free 做容量上报和
  SpaceWeighted 调度，100% VG 的 thin pool 不会出现 1.4.0 的
  `CSIStorageCapacity=0`；
- `lvm-localpv.lvmNode.nodeSelector` 只选 `openebs.io/lvmvg=lvmvg`；
- `lvm-localpv.lvmNode.tolerations` 为 blanket `operator: Exists`；
- 文件系统使用 ext4：在线扩容由 `resize2fs` 按块设备执行，不依赖
  mount path；XFS 的 `xfs_growfs` 在 LVM 的 `lvextend -r` 路径下会因
  `/dev/<vg>/<lv>` 与 `/dev/mapper/...` 不一致而失败（#432）；
- `lvm-localpv.lvmPlugin.allowedTopologies` 与 SC 的 `allowedTopologies` 一致；
- `snapshotController.enabled=true`，KubeBlocks 备份依赖。

安装后的节点调度、拓扑、tolerations 全部由 values 完成，不需要
`kubectl patch` DaemonSet。

## LVM2 兼容性

lvm-localpv README 的 Supported System 写 LVM2 2.03.21；宿主机 CentOS 8.5
是 2.03.12。驱动容器自带 Alpine 3.22 的 lvm2（2.03.32），不挂宿主机
lvm 二进制。这个组合是官方支持矩阵之外，需要先 canary 实测；通过后再
推广到全部节点。
