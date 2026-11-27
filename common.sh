#!/bin/bash
#
# 公共函数：解析 LineageOS 源码树根目录
#
# 优先级：
#   1. 显式传入的参数
#   2. LINEAGE_ROOT 环境变量
#   3. 从当前目录向上查找包含 .repo 的目录
#
# 找到后导出 LINEAGE_ROOT，供各提取脚本使用。

resolve_lineage_root() {
    local hint="${1:-}"

    if [ -n "$hint" ]; then
        if [ -d "$hint/.repo" ]; then
            (cd "$hint" && pwd)
            return 0
        fi
        echo "错误: $hint 不是 LineageOS 源码树（缺少 .repo）" >&2
        return 1
    fi

    if [ -n "${LINEAGE_ROOT:-}" ]; then
        if [ -d "$LINEAGE_ROOT/.repo" ]; then
            (cd "$LINEAGE_ROOT" && pwd)
            return 0
        fi
        echo "错误: LINEAGE_ROOT=$LINEAGE_ROOT 不是 LineageOS 源码树" >&2
        return 1
    fi

    local d="$PWD"
    while [ "$d" != "/" ]; do
        if [ -d "$d/.repo" ]; then
            echo "$d"
            return 0
        fi
        d="$(dirname "$d")"
    done

    echo "错误: 找不到 LineageOS 源码树。请设置 LINEAGE_ROOT 或在源码树内运行。" >&2
    return 1
}
