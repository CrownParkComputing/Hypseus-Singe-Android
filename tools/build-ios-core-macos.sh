#!/usr/bin/env bash
# Build the Hypseus core for arm64 iOS with Xcode on macOS. This is the
# App Store-quality core used by the release workflow; unlike the Linux
# iosbox artifact it is linked by Apple's toolchain against the current SDK.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD_DIR="${HYPSEUS_IOS_MAC_BUILD_DIR:-$REPO_ROOT/build-ios-macos}"

cmake -S "$REPO_ROOT/src" -B "$BUILD_DIR" -G Ninja \
  -DCMAKE_SYSTEM_NAME=iOS \
  -DCMAKE_OSX_SYSROOT=iphoneos \
  -DCMAKE_OSX_ARCHITECTURES=arm64 \
  -DCMAKE_OSX_DEPLOYMENT_TARGET=13.0 \
  -DCMAKE_TRY_COMPILE_TARGET_TYPE=STATIC_LIBRARY \
  -DCMAKE_POLICY_VERSION_MINIMUM=3.5 \
  -DBUILD_SHARED_LIBS=OFF \
  -DCMAKE_BUILD_TYPE=Release

cmake --build "$BUILD_DIR" --target hypseus --parallel

"$REPO_ROOT/tools/package-ios-framework.sh" "$BUILD_DIR/libhypseus.dylib"
