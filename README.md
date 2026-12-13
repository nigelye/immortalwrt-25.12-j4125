# ImmortalWrt 25.12 自动编译（J4125 / 4×Intel i225-V / x86_64）

面向软路由的自定义 ImmortalWrt 固件：内置 **iStore 应用商店**、内网穿透、NAS、容器与代理工具链，支持本地定时编译与 GitHub Actions 云端编译。

## 目标硬件

| 项目 | 配置 |
|---|---|
| CPU | Intel Celeron J4125 |
| 网卡 | 4 × Intel i225-V（`igc` 驱动，PCI 8086:15F3） |
| 内存 | 8 GB |
| 存储 | 116 GB SSD |
| 启动 | UEFI |
| 系统 | ImmortalWrt 25.12（apk 包管理，内核 6.12） |

## 目录结构

```
config/seed.config          # 要编译的包清单（改这里，不用进 menuconfig）
config/feeds.conf           # feed 源清单（含 istore / kenzok8 / nikki / oaf）
scripts/build.sh            # 本地 WSL 编译主脚本
scripts/install-feeds.sh    # 从各 feed 精确安装包，避免同名包冲突
scripts/register-schedule.ps1  # 注册 Windows 定时任务（默认每 30 天）
.github/workflows/build.yml # GitHub Actions 云端编译
```

## 内置内容

- **商店**：iStore（`luci-app-store` + `is-opkg`，走 apk 分支）
- **代理分流**：passwall（xray / sing-box / hysteria / geo 数据）、nikki + mihomo-meta
- **DNS**：AdGuardHome、smartdns、mosdns
- **网络**：mwan3、sqm、miniupnpd-nftables、OAF 应用过滤、flow offload、BBR
- **NAS**：ksmbd、hd-idle、diskman、partexp、filebrowser-go、ddnsto
- **容器 / 下载**：docker + dockerd + compose、qBittorrent
- **远程**：tailscale、zerotier、lucky、haproxy、ttyd
- **主题**：bootstrap、argon、material、glass

## 本地编译（WSL2）

```bash
# 一次性准备
wsl -d Ubuntu -u root -- apt-get install -y build-essential clang flex bison g++ gawk \
  gcc-multilib g++-multilib gettext git libncurses-dev libssl-dev python3-setuptools \
  rsync swig unzip zlib1g-dev file wget ccache libelf-dev time

# 编译（源码默认在 /home/nigel/openwrt-build/src，见 build.sh 顶部 SRC）
wsl -d Ubuntu -- bash "/mnt/d/00.project/opwnwrt编译/scripts/build.sh"
```

产物输出到 `out/<日期-时间>/`，包含 `*combined-efi.img.gz`（UEFI）、`*combined.img.gz`（BIOS）与 `sha256sums`。

注册每 30 天自动编译：

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\register-schedule.ps1
# 自定义周期：-IntervalDays 30 -At 03:00
```

## GitHub Actions 编译

- 触发：每月 1 日 19:00 UTC（北京时间每月 2 日 03:00）+ 手动 `workflow_dispatch`
- 源码放在 `/mnt`（runner 临时盘），避免根分区空间不足
- `ccache` 跨次缓存，二次编译显著提速
- 产物同时上传 Artifact（保留 30 天）并发布到 Release

> 首次全量编译在 4 核 runner 上接近 6 小时上限；若超时，手动重跑一次即可，第二次会命中 ccache。

## 刷机

1. 解压 `immortalwrt-x86-64-generic-squashfs-combined-efi.img.gz`
2. 整盘写入 SSD（BalenaEtcher / Rufus / `dd`）
3. rootfs 分区为 4 GiB，剩余空间用 LuCI 里的 DiskMan 或 partexp 扩容
4. 首次启动后打开 **iStore** 拉取索引，按需安装 openclash、linkease、全锥 NAT 等

跨版本刷机不要直接恢复旧配置（`/etc/config` 结构有差异），PPPoE 与节点配置请重新填写。

## 已知取舍（踩坑记录）

编译链路上有几个非显性陷阱，脚本已针对性处理：

| 问题 | 现象 | 处理 |
|---|---|---|
| PATH 继承 Windows 路径 | `xray-core` 报 `syntax error near unexpected token '('` | 脚本内把 PATH 重置为纯 Linux 路径，并做断言 |
| turboacc 覆盖 firewall4 | `package/install` 报 `kmod-nft-fullcone (no such package)` | 不引入 turboacc；该模块在 25.12 有 kconfig 自依赖缺陷 |
| `feeds.conf.default` 被重置 | 第三方 feed 每次丢失 | 改用不受 git 管理的 `feeds.conf` |
| `luci-app-store` 静默不启用 | `.config` 中无该项 | 它依赖 `tar.xz`，需显式带 `xz-utils` |
| shadowsocks-rust | 首次多编 40~60 分钟 Rust 工具链 | 默认关闭，协议由 sing-box / xray 覆盖 |
| git `dubious ownership` | 首次以 root 编译时全部报错 | `safe.directory '*'`，且固定用普通用户编译 |
| WSL 后台进程被回收 | `setsid` 启动的编译中途消失 | 编译需保持一个前台 wsl 会话（或由计划任务托管） |

## 修改插件

编辑 `config/seed.config` 增删 `CONFIG_PACKAGE_xxx=y`，下次编译自动生效。新增 feed 写进 `config/feeds.conf`，并在 `scripts/install-feeds.sh` 里加一行 `run -p <feed> <pkg>`。
