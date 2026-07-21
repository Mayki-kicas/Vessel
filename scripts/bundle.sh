#!/usr/bin/env bash
# Construit ContainerUI.app — un bundle .app lançable depuis le Finder/Dock.
#
# Usage : ./scripts/bundle.sh [--open]
#   --open : lance l'app une fois construite.
set -euo pipefail

cd "$(dirname "$0")/.."

APP_NAME="Vessel"           # nom affiché
PRODUCT="ContainerUI"        # nom du produit SPM (binaire)
BUNDLE_ID="com.vessel.app"
VERSION="0.1.0"
BUILD_DIR=".build/release"
APP_DIR="build/${APP_NAME}.app"

echo "▸ Compilation (release)…"
swift build -c release

echo "▸ Assemblage du bundle…"
rm -rf "${APP_DIR}"
mkdir -p "${APP_DIR}/Contents/MacOS" "${APP_DIR}/Contents/Resources"

cp "${BUILD_DIR}/${PRODUCT}" "${APP_DIR}/Contents/MacOS/${PRODUCT}"

echo "▸ Icône…"
if [[ ! -f build/AppIcon.icns ]]; then
    swift scripts/make_icon.swift build/AppIcon.icns
fi
cp build/AppIcon.icns "${APP_DIR}/Contents/Resources/AppIcon.icns"

cat > "${APP_DIR}/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>                 <string>${APP_NAME}</string>
    <key>CFBundleDisplayName</key>          <string>${APP_NAME}</string>
    <key>CFBundleIdentifier</key>           <string>${BUNDLE_ID}</string>
    <key>CFBundleExecutable</key>           <string>${PRODUCT}</string>
    <key>CFBundleIconFile</key>             <string>AppIcon</string>
    <key>CFBundleVersion</key>              <string>${VERSION}</string>
    <key>CFBundleShortVersionString</key>   <string>${VERSION}</string>
    <key>CFBundlePackageType</key>          <string>APPL</string>
    <key>LSMinimumSystemVersion</key>       <string>26.0</string>
    <key>NSHighResolutionCapable</key>      <true/>
    <!-- App régulière + présence dans la barre des menus (MenuBarExtra). -->
    <key>LSUIElement</key>                  <false/>
</dict>
</plist>
PLIST

echo "▸ Signature ad-hoc…"
codesign --force --deep --sign - "${APP_DIR}" 2>/dev/null || \
    echo "  (codesign ignoré — non bloquant en local)"

echo "✓ Bundle prêt : ${APP_DIR}"

if [[ "${1:-}" == "--open" ]]; then
    open "${APP_DIR}"
fi
