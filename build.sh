#!/bin/zsh
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
OUT_DIR="$ROOT_DIR/build"
WORK_DIR="/tmp/superright_build_$$"
APP_BUNDLE="$WORK_DIR/SuperRight.app"
APPEX_BUNDLE="$APP_BUNDLE/Contents/PlugIns/SuperRightFinderSync.appex"
ICON_SOURCE="$ROOT_DIR/Resources/AppIconSource.png"
ICON_ICNS="$ROOT_DIR/Resources/AppIcon.icns"
DMG_STAGE="$WORK_DIR/dmg_stage"
DMG_TMP="$WORK_DIR/SuperRight.dmg"
DMG_OUTPUT="$OUT_DIR/SuperRight.dmg"

trap 'rm -rf "$WORK_DIR"' EXIT

SDK_PATH="$(xcrun --show-sdk-path)"
ARCH="$(uname -m)"
TARGET="${ARCH}-apple-macosx14.0"

echo "==> 准备工作目录..."
mkdir -p "$APP_BUNDLE/Contents/MacOS"
mkdir -p "$APP_BUNDLE/Contents/Resources"
mkdir -p "$APPEX_BUNDLE/Contents/MacOS"
mkdir -p "$APPEX_BUNDLE/Contents/Resources"
mkdir -p "$OUT_DIR"

if [[ -f "$ICON_SOURCE" ]]; then
  echo "==> 生成多分辨率 AppIcon.icns..."
  swift "$ROOT_DIR/Scripts/make_icns.swift" "$ICON_SOURCE" "$ICON_ICNS"
fi

echo "==> 编译主程序 SuperRight..."
swiftc \
  -swift-version 5 \
  -O \
  -sdk "$SDK_PATH" \
  -target "$TARGET" \
  -framework AppKit \
  -framework SwiftUI \
  -framework Combine \
  -framework ImageIO \
  -framework PDFKit \
  -framework Vision \
  -framework UniformTypeIdentifiers \
  "$ROOT_DIR/Sources/Shared/AppConfig.swift" \
  "$ROOT_DIR/Sources/Shared/FileActions.swift" \
  "$ROOT_DIR/Sources/Shared/FormatConverter.swift" \
  "$ROOT_DIR/Sources/Shared/BatchRenamer.swift" \
  "$ROOT_DIR/Sources/Shared/OcrAndDiskTools.swift" \
  "$ROOT_DIR/Sources/Shared/ActionBridge.swift" \
  "$ROOT_DIR/Sources/HostApp/DesignSystem.swift" \
  "$ROOT_DIR/Sources/HostApp/ClipboardManager.swift" \
  "$ROOT_DIR/Sources/HostApp/ClipboardHistoryView.swift" \
  "$ROOT_DIR/Sources/HostApp/ConvertSheetView.swift" \
  "$ROOT_DIR/Sources/HostApp/BatchRenameSheetView.swift" \
  "$ROOT_DIR/Sources/HostApp/ImageCompressSheetView.swift" \
  "$ROOT_DIR/Sources/HostApp/OcrResultSheetView.swift" \
  "$ROOT_DIR/Sources/HostApp/DiskSpaceSheetView.swift" \
  "$ROOT_DIR/Sources/HostApp/SettingsView.swift" \
  "$ROOT_DIR/Sources/HostApp/main.swift" \
  -o "$APP_BUNDLE/Contents/MacOS/SuperRight"

echo "==> 编译访达扩展 SuperRightFinderSync.appex..."
swiftc \
  -swift-version 5 \
  -O \
  -parse-as-library \
  -application-extension \
  -sdk "$SDK_PATH" \
  -target "$TARGET" \
  -framework Cocoa \
  -framework FinderSync \
  -framework ImageIO \
  -framework PDFKit \
  -framework UniformTypeIdentifiers \
  -Xlinker -e -Xlinker _NSExtensionMain \
  "$ROOT_DIR/Sources/Shared/AppConfig.swift" \
  "$ROOT_DIR/Sources/Shared/FileActions.swift" \
  "$ROOT_DIR/Sources/Shared/FormatConverter.swift" \
  "$ROOT_DIR/Sources/Shared/ActionBridge.swift" \
  "$ROOT_DIR/Sources/FinderExtension/FinderSync.swift" \
  -o "$APPEX_BUNDLE/Contents/MacOS/SuperRightFinderSync"

echo "==> 写入 Info.plist 与图标资源..."
cp "$ROOT_DIR/Resources/AppInfo.plist" "$APP_BUNDLE/Contents/Info.plist"
cp "$ROOT_DIR/Resources/ExtensionInfo.plist" "$APPEX_BUNDLE/Contents/Info.plist"
if [[ -f "$ICON_ICNS" ]]; then
  cp "$ICON_ICNS" "$APP_BUNDLE/Contents/Resources/AppIcon.icns"
fi

echo "==> 本地临时签名 (ad-hoc codesign)..."
codesign --force --sign - --entitlements "$ROOT_DIR/Resources/Extension.entitlements" "$APPEX_BUNDLE"
codesign --force --sign - "$APP_BUNDLE"

echo "==> 打包 DMG 安装镜像..."
mkdir -p "$DMG_STAGE"
cp -R "$APP_BUNDLE" "$DMG_STAGE/"
ln -s /Applications "$DMG_STAGE/Applications"
hdiutil create \
  -volname "SuperRight" \
  -srcfolder "$DMG_STAGE" \
  -ov \
  -format UDZO \
  "$DMG_TMP" >/dev/null

echo "==> 写入产物到 $OUT_DIR..."
rm -rf "$OUT_DIR/SuperRight.app" "$DMG_OUTPUT"
cp -R "$APP_BUNDLE" "$OUT_DIR/SuperRight.app"
cp "$DMG_TMP" "$DMG_OUTPUT"

echo "==> 构建与打包完成："
echo "    App: $OUT_DIR/SuperRight.app"
echo "    DMG: $DMG_OUTPUT"

if [[ "${1:-}" == "run" ]]; then
  echo "==> 安装到 /Applications 并重启访达..."
  pkill -x SuperRight 2>/dev/null || true
  rm -rf /Applications/SuperRight.app
  cp -R "$APP_BUNDLE" /Applications/SuperRight.app
  /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f /Applications/SuperRight.app || true
  pluginkit -a /Applications/SuperRight.app/Contents/PlugIns/SuperRightFinderSync.appex || true
  pluginkit -e use -i com.superright.app.FinderSync || true
  killall Finder || true
  open /Applications/SuperRight.app --args --silent
fi
