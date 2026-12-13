#!/usr/bin/env bash
# 从各 feed 精确安装需要的包（避免同名包互相覆盖）
# 用法: install-feeds.sh <源码目录>
set -uo pipefail
SRC="${1:-/home/nigel/openwrt-build/src}"
cd "$SRC" || exit 1

run() { ./scripts/feeds install "$@" >/dev/null 2>&1; }

# 官方 luci feed
run -p luci \
  luci-app-passwall luci-app-adguardhome luci-app-smartdns luci-app-zerotier \
  luci-app-sqm luci-app-mwan3 luci-app-upnp luci-app-ttyd luci-app-dockerman \
  luci-app-qbittorrent luci-app-ksmbd luci-app-hd-idle luci-app-filebrowser-go \
  luci-app-diskman luci-app-attendedsysupgrade luci-app-package-manager \
  luci-app-commands luci-app-uhttpd luci-app-ramfree luci-app-syncdial \
  luci-theme-argon luci-theme-bootstrap luci-theme-material

# 官方 packages feed
run -p packages \
  adguardhome smartdns mosdns sing-box xray-core chinadns-ng dns2socks ipt2socks \
  microsocks geoview docker dockerd docker-compose qbittorrent ksmbd-server \
  hd-idle filebrowser zerotier tailscale haproxy mwan3 miniupnpd-nftables \
  lm-sensors v2ray-geoip v2ray-geosite

# iStore
run -p istore luci-app-store

# kenzok8 第三方
run -p kenzok8 luci-app-lucky lucky luci-app-partexp luci-app-vantage-tailscale \
  luci-theme-glass luci-app-ddnsto ddnsto

# nikki (mihomo)
run -p nikki luci-app-nikki nikki mihomo-meta

# OpenAppFilter
run -p oaf luci-app-oaf oaf

# 注意：turboacc 不再安装——它的 firewall4 覆盖包硬依赖 kmod-nft-fullcone，
# 该模块在 25.12 有 kconfig 自依赖缺陷，会导致 rootfs 组装阶段失败。

# 消除 kconfig 递归依赖：mihomo-alpha 与 mihomo-meta 互相 PROVIDES/CONFLICTS，
# 会让 kconfig 在全新环境下无限递归直至 segfault。只保留 mihomo-meta。
rm -rf package/feeds/nikki/mihomo-alpha

echo "[feeds] 包链接完成"
