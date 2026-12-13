#!/data/data/com.termux/files/usr/bin/sh
# DSH Termux self-contained installer
set -u

REPO="wcnmamrs/dsh-termux-0.2.2-rc.5"
TAG="${DSH_TAG:-v0.2.2-rc.5}"
ASSET="dsh-portable.tar.zst"
SHA_URL="https://raw.githubusercontent.com/$REPO/main/SHA256SUMS"
# 校验清单取不到时的兜底值（与下面的 TAG/ASSET 一一对应，升级时一并更新）
SHA_FALLBACK="bb6a13c0df34ddf5468e794fdfe2c0329b0ae4bc959255becb30d103da507c38"
VERSION="0.2.2-rc.5"
PREFIX="${PREFIX:-/data/data/com.termux/files/usr}"
DEST="$PREFIX/lib/node_modules/dsh-portable"
BIN="$PREFIX/bin/dsh"
WORK="${TMPDIR:-$HOME/tmp}"
PKG="$WORK/$ASSET"
TMPX=""
FORCE=0
SHA_WARN=0
[ "${1:-}" = "--force" ] && FORCE=1

if [ -t 1 ]; then
  C_OK=$(printf '\033[1;32m')
  C_ERR=$(printf '\033[1;31m')
  C_INFO=$(printf '\033[1;36m')
  C_RST=$(printf '\033[0m')
else
  C_OK=""; C_ERR=""; C_INFO=""; C_RST=""
fi

ok()   { printf '%s[OK]%s %s\n' "$C_OK" "$C_RST" "$*"; }
err()  { printf '%s[E]%s %s\n' "$C_ERR" "$C_RST" "$*" >&2; }
info() { printf '%s[i]%s %s\n' "$C_INFO" "$C_RST" "$*"; }
die()  { err "$*"; exit 1; }
step() { printf '\n%s[i]%s [%s/6] %s\n' "$C_INFO" "$C_RST" "$1" "$2"; }

install_ok() {
  [ -x "$BIN" ] || return 1
  [ -f "$DEST/lib/bin.js" ] || return 1
  [ -f "$DEST/package.json" ] || return 1
  for p in dsh-app-boot dsh-web-app dsh-agent-loop dsh-system-prompt dsh-session-persistence-jsonl node-addon-system; do
    [ -d "$DEST/node_modules/@deepseek-ai/$p" ] || return 1
  done
  [ -f "$DEST/node_modules/node-addon-require-builtin/build/Release/require_builtin.node" ] || return 1
  return 0
}

missing_items() {
  { [ -x "$BIN" ] && [ -f "$DEST/lib/bin.js" ] && [ -f "$DEST/package.json" ]; } \
    || echo "主程序文件"
  for p in dsh-app-boot dsh-web-app dsh-agent-loop dsh-system-prompt dsh-session-persistence-jsonl node-addon-system; do
    [ -d "$DEST/node_modules/@deepseek-ai/$p" ] || echo "依赖包 $p"
  done
  [ -f "$DEST/node_modules/node-addon-require-builtin/build/Release/require_builtin.node" ] \
    || echo "原生模块 require_builtin.node"
}

sources() {
  printf '%s\n' \
    "https://ghproxy.net/https://github.com/$REPO/releases/download/$TAG/$ASSET" \
    "https://gh.llkk.cc/https://github.com/$REPO/releases/download/$TAG/$ASSET" \
    "https://hk.gh-proxy.com/https://github.com/$REPO/releases/download/$TAG/$ASSET" \
    "https://ghproxy.cc/https://github.com/$REPO/releases/download/$TAG/$ASSET" \
    "https://gh-proxy.com/https://github.com/$REPO/releases/download/$TAG/$ASSET" \
    "https://ghfast.top/https://github.com/$REPO/releases/download/$TAG/$ASSET" \
    "https://github.moeyy.xyz/https://github.com/$REPO/releases/download/$TAG/$ASSET" \
    "https://github.com/$REPO/releases/download/$TAG/$ASSET"
}

expected_sha() {
  if [ -n "${SHA_CACHE:-}" ]; then
    printf '%s\n' "$SHA_CACHE"
    return 0
  fi
  for u in "$SHA_URL" "https://ghproxy.net/$SHA_URL" "https://ghfast.top/$SHA_URL"; do
    v=$(curl -fsSL --connect-timeout 10 --max-time 20 "$u" 2>/dev/null | awk -v a="$ASSET" '$2==a||$2=="*"a{print $1; exit}')
    if [ -n "${v:-}" ]; then
      SHA_CACHE="$v"
      printf '%s\n' "$v"
      return 0
    fi
  done
  if [ -n "${SHA_FALLBACK:-}" ] && [ "$TAG" = "v0.2.2-rc.5" ] && [ "$ASSET" = "dsh-portable.tar.zst" ]; then
    SHA_CACHE="$SHA_FALLBACK"
    printf '%s\n' "$SHA_FALLBACK"
    return 0
  fi
  return 1
}

verify_pkg() {
  [ -f "$PKG" ] || return 1
  actual=$(sha256sum "$PKG" 2>/dev/null | awk '{print $1}')
  [ -n "${actual:-}" ] || return 1
  if ! exp=$(expected_sha); then
    SHA_CACHE=""
    if [ "${SHA_WARN:-0}" -eq 0 ]; then
      info "无法获取校验清单，跳过哈希比对"
      SHA_WARN=1
    fi
    return 0
  fi
  [ "$actual" = "$exp" ] || return 1
  return 0
}

step 1 "环境检查"
[ -d "$PREFIX" ] || die "未检测到 Termux 环境（PREFIX=$PREFIX）"
ok "Termux 环境 $PREFIX"
case "$(uname -m)" in
  aarch64|arm64|armv8*) ok "架构 aarch64" ;;
  *) die "需要 aarch64 架构，当前 $(uname -m)。原生模块仅有 arm64 版本。" ;;
esac
command -v node >/dev/null 2>&1 || die "未安装 Node.js，请执行 pkg install nodejs"
if ! NODE_V=$(node -p "process.versions.node" 2>&1); then
  err "node 无法执行：$NODE_V"
  info "处理：pkg upgrade -y，再执行 node -v 确认，然后重跑本脚本"
  info "该报错多为 Termux 升级 nodejs 后 libc++ 版本不匹配所致"
  exit 1
fi
NODE_MAJOR=${NODE_V%%.*}
NODE_REST=${NODE_V#*.}
NODE_MINOR=${NODE_REST%%.*}
if [ "$NODE_MAJOR" -lt 24 ] || { [ "$NODE_MAJOR" -eq 24 ] && [ "$NODE_MINOR" -lt 9 ]; }; then
  die "需要 Node.js >= 24.9.0，当前 v$NODE_V"
fi
ok "Node.js v$NODE_V"
if ! command -v zstd >/dev/null 2>&1; then
  info "未找到 zstd，尝试安装"
  pkg install -y zstd >/dev/null 2>&1 || die "zstd 安装失败，请手动执行 pkg install zstd"
  command -v zstd >/dev/null 2>&1 || die "zstd 仍不可用"
fi
ok "zstd 可用"
AVAIL=$(df -k "$PREFIX" 2>/dev/null | awk 'NR==2{print $4}')
[ -n "${AVAIL:-}" ] || AVAIL=0
[ "$AVAIL" -ge 700000 ] || die "磁盘空间不足，需要约 700MB，当前可用 $((AVAIL/1024))MB"
ok "可用空间 $((AVAIL/1024))MB"

step 2 "检查现有安装"
if install_ok; then
  CUR=$("$BIN" --version 2>/dev/null) || CUR=unknown
  ok "已完整安装，版本 $CUR"
  if [ "$FORCE" -eq 0 ]; then
    info "无需操作。重装请执行 sh install.sh --force"
    info "启动：dsh web"
    exit 0
  fi
  info "已指定 --force，继续重装"
elif [ -e "$DEST" ] || [ -L "$BIN" ]; then
  info "检测到不完整安装，缺失项："
  missing_items | while read -r m; do info "  - $m"; done
  info "将清理后重装"
else
  info "未安装，开始全新安装"
fi

SELF_DIR=""
if [ -f "$0" ]; then
  SELF_DIR=$(cd "$(dirname "$0")" 2>/dev/null && pwd)
fi
LOCAL_ROOT=""
if [ -n "${SELF_DIR:-}" ] && [ -f "$SELF_DIR/dsh/lib/bin.js" ]; then
  LOCAL_ROOT="$SELF_DIR"
fi

step 3 "获取安装包"
if [ -n "$LOCAL_ROOT" ]; then
  ok "使用本地目录 $LOCAL_ROOT/dsh"
elif verify_pkg; then
  ok "本地缓存校验通过，跳过下载"
else
  mkdir -p "$WORK" || die "无法创建缓存目录 $WORK"
  if [ -f "$PKG" ]; then
    info "检测到残留文件，尝试续传"
  fi
  GOT=0
  if command -v aria2c >/dev/null 2>&1; then
    info "使用 aria2c 多线程下载"
    for u in $(sources); do
      info "源：$u"
      aria2c -x4 -s4 -k1M -c --file-allocation=none --console-log-level=warn \
        --summary-interval=0 --connect-timeout=20 --timeout=60 --max-tries=1 \
        --retry-wait=3 --header="User-Agent: Mozilla/5.0 (Android; Termux)" \
        -d "$WORK" -o "$ASSET" "$u" >/dev/null 2>&1
      if verify_pkg; then GOT=1; break; fi
      rm -f "$PKG" "$PKG.aria2"
      info "该源不可用，切换下一个"
    done
  fi
  if [ "$GOT" -eq 0 ]; then
    info "改用 curl 逐源重试"
    for u in $(sources); do
      info "源：$u"
      curl -fL --retry 5 --retry-delay 2 --retry-all-errors --connect-timeout 20 \
        --speed-limit 2048 --speed-time 120 -C - -o "$PKG" "$u" >/dev/null 2>&1
      if verify_pkg; then GOT=1; break; fi
      rm -f "$PKG" "$PKG.aria2"
      info "该源不可用，切换下一个"
    done
  fi
  if [ "$GOT" -ne 1 ]; then
    rm -f "$PKG" "$PKG.aria2"
    die "全部下载源失败或校验不通过，已清理残包，请重试"
  fi
  ok "下载并校验通过"
fi

step 4 "定位文件"
if [ -n "$LOCAL_ROOT" ]; then
  ROOT="$LOCAL_ROOT"
  ok "本地目录就绪"
else
  TMPX="$WORK/dsh-x.$$"
  rm -rf "$TMPX"
  mkdir -p "$TMPX" || die "无法创建临时目录"
  tar --zstd -xf "$PKG" -C "$TMPX" || die "解包失败，请确认 tar 与 zstd 可用"
  if [ -d "$TMPX/dsh-portable/dsh" ]; then
    ROOT="$TMPX/dsh-portable"
  elif [ -d "$TMPX/dsh" ]; then
    ROOT="$TMPX"
  else
    rm -rf "$TMPX"
    die "压缩包结构异常：未找到 dsh/ 目录"
  fi
  ok "解包完成"
fi

step 5 "安装"
rm -rf "$DEST" || die "无法清理旧目录 $DEST"
mkdir -p "$PREFIX/lib/node_modules" "$PREFIX/bin" || die "无法创建安装目录"
cp -a "$ROOT/dsh" "$DEST" || die "复制文件失败"
chmod +x "$DEST/lib/bin.js" || die "设置可执行位失败"
ln -sf "$DEST/lib/bin.js" "$BIN" || die "创建命令链接失败"
ok "已安装到 $DEST"

step 6 "验证"
CUR=$("$BIN" --version 2>/dev/null) || die "dsh 无法启动，诊断：node $DEST/lib/bin.js --version"
if [ "$CUR" = "$VERSION" ]; then
  ok "dsh $CUR 可用"
else
  info "dsh 版本 $CUR（预期 $VERSION）"
fi
command -v dsh >/dev/null 2>&1 || info "当前会话未识别 dsh，执行 hash -r 后重试"
[ -n "$TMPX" ] && rm -rf "$TMPX"
printf '\n'
ok "安装完成"
info "启动：dsh web"
info "指定端口：dsh web --port 3080 --no-open"
