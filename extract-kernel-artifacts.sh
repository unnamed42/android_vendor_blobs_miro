#!/bin/bash
#
# 从 HyperOS 固件包重建 miro 的内核产物（kernel / dtbo / dtb / modules）
#
# 用法：
#   ./extract-kernel-artifacts.sh <fastboot-ROM.tgz> [输出目录]
#
# 依赖：tar、simg2img、lpunpack、fsck.erofs、unpack_bootimg、lz4、cpio、python3
# 其中 unpack_bootimg 来自 AOSP（out/host/linux-x86/bin/），可用环境变量覆盖：
#   UNPACK_BOOTIMG=/path/to/unpack_bootimg
#
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
. "$HERE/common.sh"

TGZ="${1:?用法: $0 <fastboot-ROM.tgz>}"
LINEAGE_ROOT="$(resolve_lineage_root "${LINEAGE_ROOT:-}")"
OUT="${2:-$LINEAGE_ROOT/device/xiaomi/miro-kernel}"
UNPACK_BOOTIMG="${UNPACK_BOOTIMG:-unpack_bootimg}"

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

echo "==> 固件包: $TGZ"
echo "==> 输出目录: $OUT"

IMG_PREFIX="$(tar -tzf "$TGZ" | head -1 | cut -d/ -f1)"
echo "==> 包内前缀: $IMG_PREFIX"

echo "==> [1/8] 提取 super.img / boot.img / vendor_boot.img / dtbo.img"
tar -xzf "$TGZ" -C "$WORK" \
    "$IMG_PREFIX/images/super.img" \
    "$IMG_PREFIX/images/boot.img" \
    "$IMG_PREFIX/images/vendor_boot.img" \
    "$IMG_PREFIX/images/dtbo.img"

echo "==> [2/8] super.img 展开为 raw"
simg2img "$WORK/$IMG_PREFIX/images/super.img" "$WORK/super_raw.img"

echo "==> [3/8] 解出 vendor_dlkm_a / system_dlkm_a"
mkdir -p "$WORK/lpunpack"
lpunpack --partition=vendor_dlkm_a --partition=system_dlkm_a \
    "$WORK/super_raw.img" "$WORK/lpunpack/"

echo "==> [4/8] 解包 EROFS"
mkdir -p "$WORK/vendor_dlkm" "$WORK/system_dlkm"
fsck.erofs --extract="$WORK/vendor_dlkm" "$WORK/lpunpack/vendor_dlkm_a.img" >/dev/null
fsck.erofs --extract="$WORK/system_dlkm" "$WORK/lpunpack/system_dlkm_a.img" >/dev/null

echo "==> [5/8] 提取 kernel / dtbo / dtb / vendor_ramdisk"
mkdir -p "$WORK/boot" "$WORK/vendor_boot"
"$UNPACK_BOOTIMG" --boot_img "$WORK/$IMG_PREFIX/images/boot.img" --out "$WORK/boot" >/dev/null
"$UNPACK_BOOTIMG" --boot_img "$WORK/$IMG_PREFIX/images/vendor_boot.img" --out "$WORK/vendor_boot" >/dev/null

mkdir -p "$WORK/rd"
( cd "$WORK/rd" && lz4 -dc ../vendor_boot/vendor_ramdisk00 > ../rd.cpio && cpio -idm < ../rd.cpio 2>/dev/null )

echo "==> [6/8] 切分 vendor_boot 的拼接 FDT"
python3 - "$WORK/vendor_boot/dtb" "$WORK/dtb_split" <<'PYEOF'
import struct, re, sys, pathlib
data = open(sys.argv[1], 'rb').read()
outdir = pathlib.Path(sys.argv[2]); outdir.mkdir(exist_ok=True)
off = idx = 0
while off + 8 <= len(data):
    magic, total = struct.unpack('>II', data[off:off+8])
    if magic != 0xd00dfeed:
        break
    blob = data[off:off+total]
    m = re.search(rb'(Qualcomm Technologies, Inc\.[^\x00]{0,120})', blob)
    name = re.sub(r'[^A-Za-z0-9._-]+', '_', m.group(1).decode('ascii', 'ignore')) if m else f'dtb{idx+1}'
    idx += 1
    (outdir / f'{idx:02d}_{name}.dtb').write_bytes(blob)
    off += total
print(f'  切出 {idx} 个 dtb')
PYEOF

echo "==> [7/8] 组织输出目录"
rm -rf "$OUT/dtb" "$OUT/vendor_dlkm" "$OUT/system_dlkm" "$OUT/vendor_ramdisk"
mkdir -p "$OUT/dtb" "$OUT/vendor_dlkm" "$OUT/system_dlkm" "$OUT/vendor_ramdisk"

cp "$WORK/boot/kernel"                    "$OUT/kernel"
cp "$WORK/$IMG_PREFIX/images/dtbo.img"    "$OUT/dtbo.img"
cp "$WORK/dtb_split/"*.dtb                "$OUT/dtb/"

KMI="$(ls "$WORK/system_dlkm/lib/modules/")"
cp "$WORK/vendor_dlkm/lib/modules/"*.ko   "$OUT/vendor_dlkm/"
cp "$WORK/vendor_dlkm/lib/modules/modules.load" "$OUT/vendor_dlkm/"
mkdir -p "$OUT/system_dlkm/$KMI"
cp -r "$WORK/system_dlkm/lib/modules/$KMI/." "$OUT/system_dlkm/$KMI/"

cp "$WORK/rd/lib/modules/"*.ko            "$OUT/vendor_ramdisk/"
cp "$WORK/rd/lib/modules/modules.load"    "$OUT/vendor_ramdisk/"
cp "$WORK/rd/lib/modules/modules.load.recovery" "$OUT/vendor_ramdisk/"

echo "==> [8/8] 完成"
echo "  KMI: $KMI"
echo "  kernel:        $(stat -c%s "$OUT/kernel") bytes"
echo "  dtbo.img:      $(stat -c%s "$OUT/dtbo.img") bytes"
echo "  dtb:           $(ls "$OUT/dtb" | wc -l) 个"
echo "  vendor_dlkm:   $(ls "$OUT/vendor_dlkm/"*.ko | wc -l) 个 .ko"
echo "  system_dlkm:   $(find "$OUT/system_dlkm" -name '*.ko' | wc -l) 个 .ko"
echo "  vendor_ramdisk:$(ls "$OUT/vendor_ramdisk/"*.ko | wc -l) 个 .ko"
echo
echo "记得同步 device/xiaomi/miro/configs/kernel.mk 的 MIRO_KERNEL_VERSION:"
echo "  MIRO_KERNEL_VERSION := $KMI"
