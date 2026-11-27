#!/bin/bash
# nss-diy-part2: feeds install 之后、cp .config 之前执行, 工作目录 = openwrt/
# 只做: 品牌定制 + 12M 内核分区 + NSS 源码完整性硬校验 + 首启网络配置落盘
set -e

fail=0
err() { echo "ERROR: $*" >&2; fail=1; }
ok()  { echo "OK: $*"; }

echo "===== NSS 构建目标确认 ====="
echo "commit: $(git log -1 --format='%h %s' 2>/dev/null || echo unknown)"
echo "kernel: $(grep -E '^KERNEL_PATCHVER' target/linux/qualcommax/Makefile 2>/dev/null || echo unknown)"
grep -q '^KERNEL_PATCHVER:=6\.18$' target/linux/qualcommax/Makefile \
  && ok "kernel 6.18" || err "内核不是 6.18, NSS 补丁可能不匹配"

# ---------- 1. 品牌: LAN IP / 主机名 ----------
CG=package/base-files/files/bin/config_generate
if [ ! -f "$CG" ]; then err "找不到 $CG"; else
  sed -i 's/192\.168\.1\.1/192.168.100.1/g' "$CG"
  grep -q '192\.168\.100\.1' "$CG" && ok "LAN 192.168.100.1" || err "LAN 默认 IP 未生效"

  # VIKINGYFY 基线默认 hostname='OWRT', 与 fanchmwrt 的 hostname='...' 写法不同
  sed -i "s/hostname='OWRT'/hostname='NatserverWrt'/g" "$CG"
  grep -q "hostname='NatserverWrt'" "$CG" && ok "hostname NatserverWrt" || err "hostname 未生效"
fi

# ---------- 2. 固件名 / 描述 ----------
VM=include/version.mk
if [ ! -f "$VM" ]; then err "找不到 $VM"; else
  sed -i 's/,ImmortalWRT)/,NatserverWrt)/' "$VM"
  grep -q ',NatserverWrt)' "$VM" && ok "VERSION_DIST NatserverWrt" || err "VERSION_DIST 未生效"
fi

REL=package/base-files/files/etc/openwrt_release
if [ -f "$REL" ]; then
  sed -i "s|^DISTRIB_DESCRIPTION=.*|DISTRIB_DESCRIPTION='NatserverWrt NSS (RE-SS-01, kernel 6.18)'|" "$REL"
  grep -q 'NatserverWrt NSS' "$REL" && ok "固件描述已更新" || err "固件描述未生效"
fi

# ---------- 3. RE-SS-01 内核分区 12M (配合 12M U-Boot + 2048M GPT) ----------
IK=target/linux/qualcommax/image/ipq60xx.mk
if [ ! -f "$IK" ]; then err "找不到 $IK"; else
  sed -i '/^define Device\/jdcloud_re-ss-01$/,/^endef$/s/KERNEL_SIZE := 6144k/KERNEL_SIZE := 12288k/' "$IK"
  if sed -n '/^define Device\/jdcloud_re-ss-01$/,/^endef$/p' "$IK" | grep -q 'KERNEL_SIZE := 12288k'; then
    ok "RE-SS-01 KERNEL_SIZE := 12288k"
  else
    err "RE-SS-01 12M 内核分区补丁未生效 (上游 Device 块结构可能变了)"
  fi
  COUNT=$(grep -c 'KERNEL_SIZE := 12288k' "$IK" || true)
  [ "$COUNT" = "1" ] && ok "12288k 只出现 1 次" || err "12288k 出现 $COUNT 次, 可能误改其他设备"
fi

# ---------- 4. NSS / PPE 源码完整性校验 ----------
for f in \
  package/qca-nss/nss-firmware/Makefile \
  package/qca-nss/nss-wifi-drv/Makefile \
  package/kernel/mac80211/patches/ath11k-nss/900-ath11k-describe-the-data-path-rings-to-the-NSS-firmware.patch \
  target/linux/qualcommax/files/arch/arm64/boot/dts/qcom/ipq6018-nss.dtsi; do
  [ -f "$f" ] && ok "存在 $f" || err "缺少 $f"
done

DTS=target/linux/qualcommax/dts/ipq6000-re-ss-01.dts
if [ -f "$DTS" ]; then
  grep -q 'ipq6018-nss.dtsi' "$DTS" && ok "RE-SS-01 DTS 已挂载 NSS 节点" || err "RE-SS-01 DTS 未包含 ipq6018-nss.dtsi"
else
  err "找不到 $DTS"
fi

CD=target/linux/qualcommax/ipq60xx/config-default
if [ -f "$CD" ]; then
  grep -q '^CONFIG_QCOM_80211AX_PPE=y' "$CD" && ok "PPE 默认开启" || err "PPE 未默认开启"
  grep -q '^CONFIG_QCOM_EDMA=y' "$CD" && ok "EDMA 默认开启" || err "EDMA 未默认开启"
else
  err "找不到 $CD"
fi

# ---------- 5. 首启网络配置 (PPPoE + IPv6 PD + fw4 硬件卸载) ----------
mkdir -p files/etc/uci-defaults
cp ../overlay-nss/etc/uci-defaults/60-natserverwrt-network files/etc/uci-defaults/60-natserverwrt-network
chmod +x files/etc/uci-defaults/60-natserverwrt-network
[ -x files/etc/uci-defaults/60-natserverwrt-network ] \
  && ok "首启脚本 60-natserverwrt-network 已落盘" || err "首启脚本拷贝失败"

if [ "$fail" -ne 0 ]; then
  echo "ERROR: nss-diy-part2 校验未通过, 已停止构建" >&2
  exit 1
fi
echo "nss-diy-part2 done"
