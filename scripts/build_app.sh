#!/bin/zsh
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DIST_DIR="${REPO_ROOT}/dist"
APP_BUNDLE="${DIST_DIR}/LifeCommandCenter.app"
CONTENTS_DIR="${APP_BUNDLE}/Contents"
MACOS_DIR="${CONTENTS_DIR}/MacOS"
RESOURCES_DIR="${CONTENTS_DIR}/Resources"

BUILD_ARGS=(-c release)
if [[ -n "${LCC_SCRATCH_PATH:-}" ]]; then
  BUILD_ARGS+=(--scratch-path "$LCC_SCRATCH_PATH")
fi
if [[ "${LCC_DISABLE_SANDBOX:-0}" == "1" ]]; then
  BUILD_ARGS+=(--disable-sandbox)
fi

echo "[lcc-build] Building Swift package (release)..."
cd "${REPO_ROOT}"
swift build "${BUILD_ARGS[@]}" --product LifeCommandCenterApp
swift build "${BUILD_ARGS[@]}" --product life-cc

BIN_PATH="$(swift build "${BUILD_ARGS[@]}" --show-bin-path)"

rm -rf "${APP_BUNDLE}"
mkdir -p "${MACOS_DIR}" "${RESOURCES_DIR}"

cp "${BIN_PATH}/LifeCommandCenterApp" "${MACOS_DIR}/LifeCommandCenterApp"
cp "${BIN_PATH}/life-cc" "${DIST_DIR}/life-cc"
chmod +x "${MACOS_DIR}/LifeCommandCenterApp" "${DIST_DIR}/life-cc"

cp "${REPO_ROOT}/Sources/LifeCommandCenterCore/Resources/tides2026.json" "${RESOURCES_DIR}/tides2026.json"
if [[ -d "${BIN_PATH}/LifeCommandCenter_LifeCommandCenterCore.bundle" ]]; then
  cp -R "${BIN_PATH}/LifeCommandCenter_LifeCommandCenterCore.bundle" "${RESOURCES_DIR}/"
fi

cat > "${CONTENTS_DIR}/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key>
  <string>en</string>
  <key>CFBundleDisplayName</key>
  <string>Life Command Center</string>
  <key>CFBundleExecutable</key>
  <string>LifeCommandCenterApp</string>
  <key>CFBundleIdentifier</key>
  <string>com.autogio.life-command-center</string>
  <key>CFBundleInfoDictionaryVersion</key>
  <string>6.0</string>
  <key>CFBundleName</key>
  <string>Life Command Center</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>2.0.0</string>
  <key>CFBundleVersion</key>
  <string>2</string>
  <key>LSMinimumSystemVersion</key>
  <string>26.0</string>
  <key>NSHighResolutionCapable</key>
  <true/>
  <key>NSCalendarsFullAccessUsageDescription</key>
  <string>Life Command Center reads today's macOS Calendar events to display them beside your daily blocks.</string>
</dict>
</plist>
PLIST

echo "[lcc-build] Code signing..."
codesign --force --sign - "${DIST_DIR}/life-cc"
codesign --force --deep --sign - "${APP_BUNDLE}"

echo "[lcc-build] Built:"
echo "  App: ${APP_BUNDLE}"
echo "  CLI: ${DIST_DIR}/life-cc"
