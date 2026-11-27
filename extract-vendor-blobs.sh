#!/bin/bash
#
# 从固件 dump 重新生成 vendor blobs（vendor/xiaomi/miro 与 vendor/xiaomi/sm8750-common）
#
# 用法：
#   ./extract-vendor-blobs.sh <dump_dir>
#
# <dump_dir> 是已解包的原厂固件目录，需要包含各分区镜像（vendor、odm、
# system_ext、product 等），由 device/xiaomi/miro/extract-files.py 读取。
#
# 依赖：device/xiaomi/miro/extract-files.py 与 proprietary-files.txt（都在设备树里）。
#
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
. "$HERE/common.sh"

DUMP_DIR="${1:?用法: $0 <dump_dir>}"
LINEAGE_ROOT="$(resolve_lineage_root "${LINEAGE_ROOT:-}")"
DEVICE_TREE="$LINEAGE_ROOT/device/xiaomi/miro"

if [ ! -f "$DEVICE_TREE/extract-files.py" ]; then
    echo "错误: 找不到 $DEVICE_TREE/extract-files.py" >&2
    exit 1
fi

echo "==> 设备树: $DEVICE_TREE"
echo "==> dump 目录: $DUMP_DIR"
echo "==> 生成 vendor/xiaomi/miro 与 vendor/xiaomi/sm8750-common"

cd "$DEVICE_TREE"
./extract-files.py "$DUMP_DIR"

echo
echo "==> 完成。产物位于："
echo "    $(cd "$LINEAGE_ROOT/vendor/xiaomi/miro" 2>/dev/null && pwd || echo 'vendor/xiaomi/miro')"
echo "    $(cd "$LINEAGE_ROOT/vendor/xiaomi/sm8750-common" 2>/dev/null && pwd || echo 'vendor/xiaomi/sm8750-common')"
