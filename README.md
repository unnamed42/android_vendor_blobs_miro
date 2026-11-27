# android_vendor_blobs_miro

Redmi K80 Pro / POCO F7 Ultra（`miro`，SM8750）的**提取工具**仓库。

本仓库**不存放任何二进制产物**，只维护从原厂固件重建它们所需的脚本和清单。
内核产物与 vendor blobs 都由脚本按需生成，因此换底包时不需要重写 git 历史。

---

## 固件基线

| 项 | 值 |
|---|---|
| 固件 | HyperOS 4 `OS4.0.3.0.XOMCNXM`（Android 17，国行） |
| 发布 | 2026-11-06 |
| 包名 | `miro_images_OS4.0.3.0.XOMCNXM_20261106.0000.00_17.0_cn_1e709e50a4.tgz` |
| 大小 | 11,560,946,177 字节 |
| KMI | `6.6.118-android15-8-gf72a02f47f4b-abogki551678766-4k` |
| security patch | 2026-10-01 |

## 脚本

| 脚本 | 作用 | 产物路径 |
|---|---|---|
| `extract-kernel-artifacts.sh` | 从 fastboot 包提取 kernel / dtbo / dtb / modules | `device/xiaomi/miro-kernel/` |
| `extract-vendor-blobs.sh` | 调用设备树的 `extract-files.py` 生成 vendor blobs | `vendor/xiaomi/{miro,sm8750-common}/` |
| `scan-vendor-blobs.sh` | 对 vendor blobs 做基础安全检查 | 报告（stdout） |

## 用法

脚本需要知道 LineageOS 源码树的根目录。三种方式，优先级从高到低：

1. 在源码树内运行（脚本从当前目录向上查找 `.repo`）
2. 设置 `LINEAGE_ROOT` 环境变量
3. 作为第二个参数传入（`extract-*` 脚本）

```bash
# 内核产物
export LINEAGE_ROOT=/path/to/lineage
./extract-kernel-artifacts.sh /path/to/miro_images_OS4.0.3.0.XOMCNXM_*.tgz

# vendor blobs（dump_dir 是解包后的固件目录）
./extract-vendor-blobs.sh /path/to/dump_dir

# 安全扫描
./scan-vendor-blobs.sh            # 默认扫 $LINEAGE_ROOT/vendor/xiaomi/miro
./scan-vendor-blobs.sh --full     # 全量字符串扫描
```

依赖：`tar`、`simg2img`、`lpunpack`、`fsck.erofs`、`lz4`、`cpio`、`python3`，
以及 AOSP 的 `unpack_bootimg`（可用 `UNPACK_BOOTIMG=/path/to/unpack_bootimg` 指定）。

## 仓库边界

| 路径 | 是否入库 | 说明 |
|---|---|---|
| `android_vendor_blobs_miro`（本仓库） | ✅ | 提取脚本 + 清单 + 扫描工具 |
| `device/xiaomi/miro-kernel/` | ❌ | 由 `extract-kernel-artifacts.sh` 生成 |
| `device/xiaomi/miro-kernel/{kernel,dtbo.img,dtb,vendor_dlkm,system_dlkm,vendor_ramdisk}` | ❌ | 同上 |
| `vendor/xiaomi/miro/` | ❌ | 由 `extract-vendor-blobs.sh` 生成（约 4.3 GB） |
| `vendor/xiaomi/sm8750-common/` | ❌ | 同上 |
| `device/xiaomi/miro/`（设备树） | ✅ | 另一个仓库，含 `extract-files.py` 与 `proprietary-files.txt` |

## 安全说明

`scan-vendor-blobs.sh` 做静态字符串级筛查（setuid、硬编码 IP/域名、`sh`/`su`
引用、可疑文件名），能筛掉「明显被动过手脚」的情况，但**不能替代深度逆向**，
也无法验证固件本身的来源可信度。真正的防线是只从官方源下载固件、保持 SELinux
enforcing、必要时用网络防火墙限制 vendor 进程出站。
