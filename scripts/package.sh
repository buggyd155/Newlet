#!/bin/bash
# 把已验签的 Newlet 应用包放入只读压缩磁盘映像。
set -euo pipefail

if [[ $# -ne 2 ]]; then
  echo "用法：scripts/package.sh <Newlet.app> <输出目录>" >&2
  exit 2
fi
if [[ ! -d "$1" || -L "$1" ]]; then
  echo "请选择已构建的 Newlet.app 应用包。" >&2
  exit 1
fi
APP="$(cd "$1" && pwd -P)"
OUT="$(mkdir -p "$2" && cd "$2" && pwd -P)"
IMAGE="$OUT/Newlet.dmg"
if [[ -e "$IMAGE" || -L "$IMAGE" ]]; then
  echo "输出目录已有 Newlet.dmg，请使用一个新目录。" >&2
  exit 1
fi

cd "$(dirname "$0")/.."
PLIST="$APP/Contents/Info.plist"
[[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$PLIST")" == local.superright ]]
[[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleDisplayName' "$PLIST")" == Newlet ]]
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$PLIST")"
if [[ ! "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  echo "无法确认 Newlet 的版本号。" >&2
  exit 1
fi
/usr/bin/codesign --verify --strict --deep "$APP"

WORK="$(mktemp -d "$OUT/.superright-package.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
mkdir "$WORK/content"
/usr/bin/ditto "$APP" "$WORK/content/Newlet.app"
cp docs/使用说明.txt "$WORK/content/使用说明.txt"
cp LICENSE "$WORK/content/LICENSE.txt"
/usr/bin/codesign --verify --strict --deep "$WORK/content/Newlet.app"
/usr/bin/hdiutil create -srcfolder "$WORK/content" -volname "Newlet $VERSION" -format UDZO "$WORK/Newlet.dmg"
/usr/bin/hdiutil verify "$WORK/Newlet.dmg"
mv -n "$WORK/Newlet.dmg" "$IMAGE"
[[ ! -e "$WORK/Newlet.dmg" ]] || { echo "输出路径已被占用。" >&2; exit 1; }
printf '%s\n' "$IMAGE"
