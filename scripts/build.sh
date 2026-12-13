#!/usr/bin/env bash
# ============================================================
# ImmortalWrt 25.12 定时编译脚本（在 WSL Ubuntu 内运行）
#   SKIP_PULL=1  跳过源码更新
#   JOBS=4       指定并行度
# ============================================================
set -uo pipefail

# WSL 会继承 Windows PATH（含 "Program Files (x86)" 这类带括号/空格的路径），
# 一旦被 golang-build.sh 之类的 bash -c 使用就会语法错误，必须隔离。
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin

SRC=/home/nigel/openwrt-build/src
WIN=/mnt/d/00.project/opwnwrt编译
SEED="$WIN/config/seed.config"
JOBS="${JOBS:-5}"
STAMP=$(date +%Y%m%d-%H%M)
RUN_DIR="$WIN/out/$STAMP"
LOG="$WIN/logs/build-$STAMP.log"
LOCK=/tmp/openwrt-build.lock

mkdir -p "$WIN/logs" "$RUN_DIR"

# 防止任务重入
exec 9>"$LOCK"
if ! flock -n 9; then
  echo "[skip] 已有编译任务在运行"
  exit 1
fi

# 全部输出同时写日志
exec > >(tee -a "$LOG") 2>&1

echo "======================================================"
echo " 开始编译  $STAMP"
echo " 源码目录  $SRC"
echo " 配置文件  $SEED"
echo " 并行度    -j$JOBS"
echo "======================================================"

cd "$SRC" || { echo "[ERR] 源码目录不存在"; exit 1; }

# git 所有权检查豁免（编译机专用，避免 safe.directory 报错）
git config --global --add safe.directory '*' 2>/dev/null

# 自检：PATH 不能残留 Windows 路径（历史上导致 xray-core 构建脚本语法错误）
case "$PATH" in
  *"/mnt/c/"*) echo "[ERR] PATH 仍包含 Windows 路径，中止: $PATH"; exit 1 ;;
esac

# 自检：磁盘空间（完整编译约需 40G 临时空间）
AVAIL_G=$(df -BG --output=avail "$SRC" | tail -1 | tr -dc '0-9')
echo "可用磁盘: ${AVAIL_G}G"
if [[ "${AVAIL_G:-0}" -lt 30 ]]; then
  echo "[ERR] 磁盘剩余不足 30G，编译很可能中途失败"
  exit 1
fi

# ---------- 1. 更新源码 ----------
if [[ "${SKIP_PULL:-0}" != "1" ]]; then
  echo "[1/7] 更新源码 ..."
  if git fetch --depth 1 origin openwrt-25.12 && git reset --hard FETCH_HEAD; then
    echo "[ok] 源码已更新"
  else
    echo "[warn] 源码更新失败，继续用当前版本"
  fi
fi
git log -1 --format='源码版本: %h %ci %s'

# ---------- 2. 更新 feeds ----------
echo "[2/7] 更新 feeds ..."
# git reset 会把 feeds.conf.default 还原，所以 feed 清单用不受 git 管理的 feeds.conf
cp "$WIN/config/feeds.conf" feeds.conf || { echo "[ERR] 缺少 config/feeds.conf"; exit 1; }
./scripts/feeds update -a || { echo "[ERR] feeds update 失败"; exit 1; }
bash "$WIN/scripts/install-feeds.sh" "$SRC" || echo "[warn] 部分包安装失败"

# ---------- 3. 生成 .config ----------
echo "[3/7] 应用配置 ..."
cp "$SEED" .config || { echo "[ERR] 配置文件不可读: $SEED"; exit 1; }
make defconfig || { echo "[ERR] make defconfig 失败"; exit 1; }

# ---------- 4. 校验关键项 ----------
echo "[4/7] 校验关键包 ..."
MISSING=0
for p in luci-app-store luci-app-passwall kmod-igc luci-app-dockerman tailscale ipt2socks; do
  if grep -q "^CONFIG_PACKAGE_$p=y" .config; then
    echo "  [ok]   $p"
  else
    echo "  [miss] $p"
    MISSING=1
  fi
done
if [[ "$(grep -c '^CONFIG_PACKAGE' .config)" -lt 100 ]]; then
  echo "[ERR] .config 包数量异常，可能配置未生效"
  exit 1
fi
[[ $MISSING -eq 1 ]] && echo "[warn] 有关键包未启用，请检查 seed.config"

# ---------- 5. 预下载 ----------
echo "[5/7] 预下载软件包源码 ..."
make download -j8 || echo "[warn] 部分下载失败，编译时会重试"

# ---------- 6. 编译 ----------
echo "[6/7] 开始编译（预计 1~3 小时）..."
START=$(date +%s)
if ! make -j"$JOBS"; then
  echo "[ERR] 编译失败，日志: $LOG"
  echo "------ 失败的包 ------"
  grep -E "ERROR: package/.* failed to build|unable to select packages|ERROR: unable to select" -A3 "$LOG" | tail -20
  echo "---------------------"
  echo "常见原因：第三方包与当前内核/版本不兼容，或依赖被 seed.config 关掉了"
  echo "处理：注释掉 seed.config 里对应的 CONFIG_PACKAGE_xxx 后重跑（增量编译很快）"
  exit 1
fi
echo "[ok] 编译完成，耗时 $(( ($(date +%s) - START) / 60 )) 分钟"

# ---------- 7. 收集产物 ----------
echo "[7/7] 收集固件 ..."
cp -v bin/targets/x86/64/*combined-efi.img.gz "$RUN_DIR"/ 2>/dev/null
cp -v bin/targets/x86/64/*combined.img.gz     "$RUN_DIR"/ 2>/dev/null
cp -v bin/targets/x86/64/sha256sums           "$RUN_DIR"/ 2>/dev/null
cp -v bin/targets/x86/64/config.buildinfo     "$RUN_DIR"/ 2>/dev/null
git log -1 --format='%h %ci %s' > "$RUN_DIR/source-version.txt"
cp .config "$RUN_DIR/config.full.txt"

echo
echo "======================================================"
echo " 编译成功"
echo " 产物目录: $RUN_DIR"
ls -lh "$RUN_DIR"
echo "======================================================"
