#!/bin/bash
# nss-diy-part1: feeds update 之前执行, 工作目录 = openwrt/
# NSS 固件 / NSS Wi-Fi 驱动 / PPE 驱动都在 VIKINGYFY 源码树内, 不需要额外第三方源。
# 这里不加任何 feed, 避免同名 luci / packages 包覆盖基线里的 NSS 依赖。
set -e

echo "===== NSS 构建使用的 feeds ====="
cat feeds.conf.default

if [ ! -f package/qca-nss/nss-firmware/Makefile ] || [ ! -f package/qca-nss/nss-wifi-drv/Makefile ]; then
  echo "ERROR: 源码树里找不到 package/qca-nss, 请确认 REPO_URL/REPO_BRANCH 指向带 NSS 的分支" >&2
  exit 1
fi
echo "OK: package/qca-nss 已就位"
