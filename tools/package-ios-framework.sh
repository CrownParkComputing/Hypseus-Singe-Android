#!/usr/bin/env bash
# Package libhypseus.dylib as a single-architecture iOS framework and sync the
# SwiftPM .xcframework wrapper used by plugins/hypseus_bridge.
set -euo pipefail

if [ "$#" -ne 1 ]; then
  echo "usage: $0 /path/to/libhypseus.dylib" >&2
  exit 2
fi

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DYLIB="$1"
OUT_FRAMEWORK_DIR="${HYPSEUS_IOS_FRAMEWORK_DIR:-$REPO_ROOT/flutter_app/ios/Frameworks}"
PLUGIN_PKG="$REPO_ROOT/plugins/hypseus_bridge/ios/hypseus_bridge"
XCFW_ROOT="$PLUGIN_PKG/hypseus.xcframework"
XCFW_SLICE="$XCFW_ROOT/ios-arm64/hypseus.framework"

if [ ! -f "$DYLIB" ]; then
  echo "error: expected dylib missing: $DYLIB" >&2
  exit 1
fi

mkdir -p "$OUT_FRAMEWORK_DIR/hypseus.framework"
cp "$DYLIB" "$OUT_FRAMEWORK_DIR/hypseus.framework/hypseus"
chmod 755 "$OUT_FRAMEWORK_DIR/hypseus.framework/hypseus"

if command -v install_name_tool >/dev/null 2>&1; then
  install_name_tool -id @rpath/hypseus.framework/hypseus "$OUT_FRAMEWORK_DIR/hypseus.framework/hypseus" 2>/dev/null || \
    llvm-install-name-tool -id @rpath/hypseus.framework/hypseus "$OUT_FRAMEWORK_DIR/hypseus.framework/hypseus"
else
  llvm-install-name-tool -id @rpath/hypseus.framework/hypseus "$OUT_FRAMEWORK_DIR/hypseus.framework/hypseus"
fi

cat > "$OUT_FRAMEWORK_DIR/hypseus.framework/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>CFBundleExecutable</key><string>hypseus</string>
  <key>CFBundleIdentifier</key><string>com.crownparkcomputing.hypseus</string>
  <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
  <key>CFBundleName</key><string>hypseus</string>
  <key>CFBundlePackageType</key><string>FMWK</string>
  <key>CFBundleShortVersionString</key><string>2.12.1</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>MinimumOSVersion</key><string>13.0</string>
</dict>
</plist>
PLIST

rm -rf "$XCFW_SLICE"
mkdir -p "$(dirname "$XCFW_SLICE")"
cp -a "$OUT_FRAMEWORK_DIR/hypseus.framework" "$XCFW_SLICE"
cat > "$XCFW_ROOT/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>AvailableLibraries</key>
  <array>
    <dict>
      <key>BinaryPath</key><string>hypseus.framework/hypseus</string>
      <key>LibraryIdentifier</key><string>ios-arm64</string>
      <key>LibraryPath</key><string>hypseus.framework</string>
      <key>SupportedArchitectures</key><array><string>arm64</string></array>
      <key>SupportedPlatform</key><string>ios</string>
    </dict>
  </array>
  <key>CFBundlePackageType</key><string>XFWK</string>
  <key>XCFrameworkFormatVersion</key><string>1.0</string>
</dict>
</plist>
PLIST

echo "packaged: $OUT_FRAMEWORK_DIR/hypseus.framework/hypseus"
ls -lh "$OUT_FRAMEWORK_DIR/hypseus.framework/hypseus"
