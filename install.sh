#!/bin/bash
# My Sticky 安装 / 更新。在「终端」里运行：
#   curl -fsSL https://squarex1989.github.io/my-follow-ups/install.sh | bash
# 下载 Electron（官方发布包，按写死的 sha256 校验）和 My Sticky 的代码，拼成 app，装进「应用程序」再打开。
# 已经装了同一版 Electron 的，直接拿装好的那份换掉代码，不再下载 Electron。
# app 内更新也用它：--stage <目录> 只拼出 app 放在那儿，不装（apps/desktop/updater.cjs）。
set -euo pipefail

SITE="${FU_SITE:-https://github.com/squarex1989/my-follow-ups/releases/download/v0.1.0-20261230-154523}"
VERSION="0.1.0"
BUILD="0.1.0+2026-12-30T15:45:23.953Z"
ELECTRON_VERSION="38.8.6"
ELECTRON_SHA256="8a9238f83e440394f4165a3a48e67625d4d00b9d45b5264e9552c144960b7523"
ELECTRON_URLS="https://github.com/electron/electron/releases/download/v38.8.6/electron-v38.8.6-darwin-arm64.zip https://npmmirror.com/mirrors/electron/38.8.6/electron-v38.8.6-darwin-arm64.zip"
CODE_FILE="app-0.1.0-20261230-154523.tgz"
CODE_SHA256="503a544c548c5043fcb0765d811d85e75041543e1d3d6a9172008189c3c3fc8a"
DISPLAY="My Sticky"
NAME="My Follow-ups"  # Keep the update staging name and executable compatible with installed versions.
BUNDLE_ID="local.followups.desktop"
DEST_DIR="${FU_INSTALL_DIR:-/Applications}"

# 提示跟着系统语言（和 app 一样看「首选语言」的第一个），取不到再看终端的 LANG
SYS_LANG="$(defaults read -g AppleLanguages 2>/dev/null | sed -n 2p | tr -d ' ",' || true)"
case "${SYS_LANG:-${LC_ALL:-${LC_MESSAGES:-${LANG:-}}}}" in zh*) ZH=1 ;; *) ZH= ;; esac
say() { if [ -n "$ZH" ]; then echo "$1"; else echo "$2"; fi; }
die() { say "✗ $1" "✗ $2" >&2; exit 1; }

STAGE="" CODE="" ELECTRON="" BASE=""
while [ $# -gt 0 ]; do
  case "$1" in
    --stage) STAGE="$2"; shift 2 ;;
    --code) CODE="$2"; shift 2 ;;
    --electron) ELECTRON="$2"; shift 2 ;;
    --base) BASE="$2"; shift 2 ;;
    *) die "不认识的参数：$1" "Unknown option: $1" ;;
  esac
done

[ "$(uname -s)" = Darwin ] || die "只能装在 Mac 上" "macOS only"
[ "$(uname -m)" = arm64 ] || die "只支持 Apple 芯片的 Mac" "Apple silicon Macs only"
[ "$(sw_vers -productVersion | cut -d. -f1)" -ge 12 ] || die "需要 macOS 12 或更新的版本" "Needs macOS 12 or later"

WORK="$(mktemp -d "${TMPDIR:-/tmp}/follow-ups-install.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
sha() { shasum -a 256 "$1" | cut -d' ' -f1; }
fetch() { curl -fsSL --retry 2 --connect-timeout 15 "$1" -o "$2"; }

# 1. 代码
if [ -z "$CODE" ]; then
  say "下载 My Sticky ${VERSION}…" "Downloading My Sticky ${VERSION}…"
  CODE="$WORK/code.tgz"
  fetch "$SITE/$CODE_FILE" "$CODE" || die "下载失败，请检查网络后重试。" "Download failed. Check your connection and try again."
fi
[ "$(sha "$CODE")" = "$CODE_SHA256" ] || die "下载的代码校验对不上" "The downloaded code failed its checksum"

# 2. Electron：已经装了同一版的，拿装好的那份；否则下载官方的
DEST="$DEST_DIR/$DISPLAY.app"
if [ ! -d "$DEST" ] && [ -d "$DEST_DIR/$NAME.app" ]; then DEST="$DEST_DIR/$NAME.app"; fi
installed="${BASE:-$DEST}"
ev() { plutil -extract CFBundleVersion raw "$1/Contents/Frameworks/Electron Framework.framework/Resources/Info.plist" 2>/dev/null || true; }
APP="$WORK/$NAME.app"
if [ -z "$ELECTRON" ] && [ -d "$installed" ] && [ "$(ev "$installed")" = "$ELECTRON_VERSION" ]; then
  ditto "$installed" "$APP"
  rm -rf "$APP/Contents/Resources/app"
else
  if [ -z "$ELECTRON" ]; then
    say "下载 Electron ${ELECTRON_VERSION}（约 110 MB）…" "Downloading Electron $ELECTRON_VERSION (about 110 MB)…"
    ELECTRON="$WORK/electron.zip"; ok=
    for u in $ELECTRON_URLS; do
      if fetch "$u" "$ELECTRON" && [ "$(sha "$ELECTRON")" = "$ELECTRON_SHA256" ]; then ok=1; break; fi
    done
    [ -n "$ok" ] || die "Electron 下载不下来或者校验对不上" "Couldn't download Electron, or it failed its checksum"
  else
    [ "$(sha "$ELECTRON")" = "$ELECTRON_SHA256" ] || die "Electron 校验对不上" "Electron failed its checksum"
  fi
  mkdir -p "$WORK/electron"
  ditto -x -k "$ELECTRON" "$WORK/electron"
  mv "$WORK/electron/Electron.app" "$APP"
  # 可执行文件不能叫 Electron（Electron 按这个名字判断是不是打包好的 app）
  mv "$APP/Contents/MacOS/Electron" "$APP/Contents/MacOS/$NAME"
  rm -f "$APP/Contents/Resources/default_app.asar"
fi

# 3. 放进代码，改名字和版本，签名
mkdir -p "$APP/Contents/Resources/app"
tar -xzf "$CODE" -C "$APP/Contents/Resources/app"
cp "$APP/Contents/Resources/app/apps/desktop/assets/icon.icns" "$APP/Contents/Resources/electron.icns"
P="$APP/Contents/Info.plist"
for kv in "CFBundleName=$DISPLAY" "CFBundleDisplayName=$DISPLAY" "CFBundleExecutable=$NAME" "CFBundleIdentifier=$BUNDLE_ID" \
  "CFBundleShortVersionString=$VERSION" "CFBundleVersion=$VERSION" "NSHumanReadableCopyright="; do
  plutil -replace "${kv%%=*}" -string "${kv#*=}" "$P"
done
codesign --force --deep --sign - "$APP" >/dev/null 2>&1 || die "签名失败" "Signing failed"
codesign --verify --deep --strict "$APP" || die "签名校验没过" "Signature check failed"

# 4a. app 内更新：只拼好放着，由 app 退出后换上
if [ -n "$STAGE" ]; then
  mkdir -p "$STAGE"; rm -rf "$STAGE/$NAME.app"; mv "$APP" "$STAGE/"
  echo "$STAGE/$NAME.app"; exit 0
fi

# 4b. 装进「应用程序」：开着的先关掉（后台不用管，新版本打开时会换掉旧的后台）
# 「应用程序」写不了，但装着的 app 是你的（比如装的时候是管理员、现在不是了）：只换 app 里面的 Contents
INSIDE=
if [ ! -w "$DEST_DIR" ]; then
  if [ -d "$DEST" ] && [ -w "$DEST" ] && [ -w "$DEST/Contents" ]; then INSIDE=1
  else die "没有权限写 ${DEST_DIR}。可以装到自己的「应用程序」：FU_INSTALL_DIR=~/Applications 再运行一次" "Can't write to $DEST_DIR. Install to your own folder instead: run again with FU_INSTALL_DIR=~/Applications"; fi
fi
running() { pgrep -f "$DEST/Contents/MacOS/$NAME" >/dev/null 2>&1; }
if running; then
  say "先关掉正在运行的 My Sticky…" "Closing the running My Sticky…"
  osascript -e "quit app id \"$BUNDLE_ID\"" >/dev/null 2>&1 || true
  i=0; while running && [ $i -lt 50 ]; do sleep 0.2; i=$((i + 1)); done
  running && pkill -f "$DEST/Contents/MacOS/$NAME" || true
  sleep 1
fi
if [ -n "$INSIDE" ]; then
  OLD="$WORK/Contents.old"
  { mv "$DEST/Contents" "$OLD" && mv "$APP/Contents" "$DEST/Contents"; } || { [ -d "$DEST/Contents" ] || mv "$OLD" "$DEST/Contents"; die "装不进去" "Couldn't install"; }
  rm -rf "$OLD"; touch "$DEST"
else
  rm -rf "$DEST.old"
  [ -d "$DEST" ] && mv "$DEST" "$DEST.old"
  mv "$APP" "$DEST" || { [ -d "$DEST.old" ] && mv "$DEST.old" "$DEST"; die "装不进去" "Couldn't install"; }
  rm -rf "$DEST.old"
fi
say "✓ 装好了：${DEST}（${VERSION}）" "✓ Installed: $DEST ($VERSION)"
[ -n "${FU_NO_OPEN:-}" ] || open "$DEST"
