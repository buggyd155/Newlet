#!/bin/bash
# 使用 macOS Command Line Tools 构建并签名 Newlet。
set -euo pipefail

if [[ $# != 1 ]]; then
  echo "用法：scripts/build.sh <输出目录>" >&2
  exit 2
fi
OUT="$(mkdir -p "$1" && cd "$1" && pwd -P)"
DEST="$OUT/Newlet.app"
if [[ -e "$DEST" || -L "$DEST" ]]; then
  echo "输出目录已有 Newlet.app，请使用一个新目录。" >&2
  exit 1
fi

cd "$(dirname "$0")/.."
WORK="$(mktemp -d "$OUT/.superright-build.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
APP="$WORK/Newlet.app"
EXT="$APP/Contents/PlugIns/NewletFinder.appex"
TARGET="$(uname -m)-apple-macos13.0"
SDK="$(xcrun --sdk macosx --show-sdk-path)"
SWIFT_FLAGS=(-swift-version 5 -O -sdk "$SDK" -target "$TARGET" -module-cache-path "$WORK/modules")
SIGNING_IDENTITY=-

mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/Templates" "$EXT/Contents/MacOS"
cp Resources/App-Info.plist "$APP/Contents/Info.plist"
cp Resources/Extension-Info.plist "$EXT/Contents/Info.plist"
cp Resources/Templates/{word.docx,excel.xlsx,powerPoint.pptx,text.txt,markdown.md} "$APP/Contents/Resources/Templates/"
cp LICENSE "$APP/Contents/Resources/LICENSE"

xcrun swiftc "${SWIFT_FLAGS[@]}" Sources/Shared/BrandMark.swift scripts/icon/main.swift -o "$WORK/make-icon"
mkdir "$WORK/AppIcon.iconset"
if [[ -f Resources/AppIcon.png ]]; then
  "$WORK/make-icon" "$WORK/AppIcon.iconset" Resources/AppIcon.png
else
  "$WORK/make-icon" "$WORK/AppIcon.iconset"
fi
/usr/bin/iconutil -c icns "$WORK/AppIcon.iconset" -o "$APP/Contents/Resources/AppIcon.icns"
if [[ -f Resources/ToolbarIcon.png ]]; then
  mkdir -p "$EXT/Contents/Resources"
  cp Resources/ToolbarIcon.png "$EXT/Contents/Resources/"
fi

xcrun swiftc "${SWIFT_FLAGS[@]}" \
  -module-name NewletFinder -parse-as-library -application-extension \
  -framework Cocoa -framework FinderSync -Xlinker -e -Xlinker _NSExtensionMain \
  Sources/FinderMenuExtension/*.swift Sources/Shared/*.swift -o "$EXT/Contents/MacOS/NewletFinder"
xcrun swiftc "${SWIFT_FLAGS[@]}" -module-name Newlet -framework Cocoa -framework FinderSync -framework Security \
  Sources/FinderMenu/*.swift Sources/Shared/*.swift -o "$APP/Contents/MacOS/Newlet"

/usr/bin/codesign --force -s "$SIGNING_IDENTITY" --entitlements Resources/Extension.entitlements "$EXT"
/usr/bin/codesign --force -s "$SIGNING_IDENTITY" "$APP"
/usr/bin/codesign --verify --strict --deep "$APP"
mv -n "$APP" "$DEST"
[[ ! -e "$APP" ]] || { echo "输出路径已被占用。" >&2; exit 1; }
printf '%s\n' "$DEST"
