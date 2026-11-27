#!/bin/bash
#
# 对 vendor blobs 做基础安全扫描
#
# 用法：
#   ./scan-vendor-blobs.sh [vendor_dir] [--full]
#
#   默认扫描 ../vendor/xiaomi/miro（相对本脚本）
#   --full：全量字符串扫描（默认抽样，约 300 个 .so）
#
# 扫描项：
#   1. ELF 文件统计
#   2. setuid / setgid 文件
#   3. 可执行文件清单
#   4. 硬编码公网 IPv4
#   5. 硬编码域名
#   6. 调用 /system/bin/sh 或 su 的二进制
#   7. 可疑文件名（脚本、隐藏文件、临时文件）
#
# 退出码：0 = 未发现问题；1 = 发现可疑项
#
set -uo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
. "$HERE/common.sh"

LINEAGE_ROOT="$(resolve_lineage_root "${LINEAGE_ROOT:-}")"
VENDOR_DIR="${1:-$LINEAGE_ROOT/vendor/xiaomi/miro}"
MODE="${2:-sample}"

if [ ! -d "$VENDOR_DIR" ]; then
    echo "错误: vendor 目录不存在: $VENDOR_DIR" >&2
    echo "用法: $0 [vendor_dir] [--full]" >&2
    exit 2
fi

VENDOR_DIR="$(cd "$VENDOR_DIR" && pwd)"
SAMPLES=300
[ "$MODE" = "--full" ] && SAMPLES=0

FINDINGS=0
report() { printf '%-40s %s\n' "$1" "$2"; }
flag()   { FINDINGS=$((FINDINGS+1)); printf '  [!] %s\n' "$*"; }

echo "============================================================"
echo " vendor blobs 基础扫描"
echo " 目录: $VENDOR_DIR"
echo " 模式: $([ "$SAMPLES" = 0 ] && echo 全量 || echo "抽样 $SAMPLES")"
echo "============================================================"
echo

# ---------- 1. 统计 ----------
echo "[1] 文件统计"
TOTAL=$(find "$VENDOR_DIR" -type f -not -path '*/.git/*' 2>/dev/null | wc -l)
ELF=$(find "$VENDOR_DIR" -type f -not -path '*/.git/*' \( -name '*.so' -o -name '*.so.*' -o -perm -u+x \) 2>/dev/null | wc -l)
SIZE=$(du -sh "$VENDOR_DIR" 2>/dev/null | cut -f1)
report "总文件数" "$TOTAL"
report "ELF 候选数" "$ELF"
report "总大小" "$SIZE"
echo

# ---------- 2. setuid / setgid ----------
echo "[2] setuid / setgid"
SUID=$(find "$VENDOR_DIR" -type f -not -path '*/.git/*' \( -perm -4000 -o -perm -2000 \) 2>/dev/null)
if [ -n "$SUID" ]; then
    flag "发现 setuid/setgid 文件:"
    echo "$SUID" | sed 's/^/      /'
else
    report "结果" "无（正常）"
fi
echo

# ---------- 3. 可执行文件 ----------
echo "[3] 可执行文件（前 20 个）"
find "$VENDOR_DIR/proprietary" -type f -perm -u+x 2>/dev/null | head -20 | sed 's/^/    /'
EXEC_COUNT=$(find "$VENDOR_DIR/proprietary" -type f -perm -u+x 2>/dev/null | wc -l)
report "可执行文件总数" "$EXEC_COUNT"
echo

# ---------- 4. 硬编码公网 IPv4 ----------
echo "[4] 硬编码公网 IPv4"
IPS=$(find "$VENDOR_DIR/proprietary" -type f -name '*.so' 2>/dev/null | head -"$SAMPLES" | xargs -r strings -a 2>/dev/null \
    | grep -aoE '\b([0-9]{1,3}\.){3}[0-9]{1,3}\b' \
    | grep -vE '^(0\.|127\.|192\.168\.|10\.|172\.(1[6-9]|2[0-9]|3[01])\.|169\.254\.|255\.|224\.|9\.9\.9\.9|8\.8\.8\.8|8\.8\.4\.4|1\.1\.1\.1|1\.0\.0\.1)' \
    | sort | uniq -c | sort -rn | head -20)
if [ -n "$IPS" ]; then
    echo "$IPS" | sed 's/^/    /'
else
    report "结果" "未发现（排除私有网段后）"
fi
echo

# ---------- 5. 硬编码域名 ----------
echo "[5] 硬编码域名"
DOMAINS=$(find "$VENDOR_DIR/proprietary" -type f -name '*.so' 2>/dev/null | head -"$SAMPLES" | xargs -r strings -a 2>/dev/null \
    | grep -aoE 'https?://[a-zA-Z0-9._-]+' \
    | sed 's|https\?://||' \
    | grep -vE '^(www\.)?(w3\.org|github\.com|git-lfs\.github\.com|android\.googlesource\.com|ns\.(adobe|google|xiaomi|apple|adobe)\.com|json-schema\.org|www\.iec\.ch|schemas\.android\.com|xmlns\.com|apache\.org|opensource\.org)$' \
    | sort | uniq -c | sort -rn | head -20)
if [ -n "$DOMAINS" ]; then
    echo "$DOMAINS" | sed 's/^/    /'
    echo "    （以上为非常见开发域名，需人工确认）"
else
    report "结果" "仅常见开发/标准域名"
fi
echo

# ---------- 6. sh / su 调用 ----------
echo "[6] 调用 /system/bin/sh 或 su"
SUSPECT_EXEC=0
while IFS= read -r f; do
    if strings -a "$f" 2>/dev/null | grep -qE '^/system/bin/(sh|su)$'; then
        flag "可疑: $f"
        SUSPECT_EXEC=$((SUSPECT_EXEC+1))
    fi
done < <(find "$VENDOR_DIR/proprietary" -type f -perm -u+x 2>/dev/null)
[ "$SUSPECT_EXEC" -eq 0 ] && report "结果" "未发现"
echo

# ---------- 7. 可疑文件名 ----------
echo "[7] 可疑文件名"
SUSPICIOUS=$(find "$VENDOR_DIR/proprietary" -type f \( -name '*.sh' -o -name '*.py' -o -name '*.pl' -o -name '.*' \) 2>/dev/null | head -20)
if [ -n "$SUSPICIOUS" ]; then
    echo "$SUSPICIOUS" | sed 's/^/    /'
    echo "    （脚本/隐藏文件，需人工确认）"
else
    report "结果" "无"
fi
echo

# ---------- 汇总 ----------
echo "============================================================"
if [ "$FINDINGS" -eq 0 ]; then
    echo " 结果: 未发现明显可疑项"
    echo "============================================================"
    exit 0
else
    echo " 结果: 发现 $FINDINGS 项可疑内容，请人工复核"
    echo "============================================================"
    exit 1
fi
