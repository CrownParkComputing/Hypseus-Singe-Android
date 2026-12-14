#!/usr/bin/env bash
# Cross-build the Hypseus core for arm64 iOS on Linux using mobaiapp/iosbox.
# Output: build-ios/hypseus.dylib plus ios/Frameworks/hypseus.framework/hypseus.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DEFAULT_IOSBOX_IMAGE="mobaiapp/iosbox:latest"
if docker image inspect iosbox-retrobluth:latest >/dev/null 2>&1; then
  DEFAULT_IOSBOX_IMAGE="iosbox-retrobluth:latest"
fi
IMAGE="${IOSBOX_IMAGE:-$DEFAULT_IOSBOX_IMAGE}"
SDK_VOLUME="${IOSBOX_SDK_VOLUME:-iosbox-sdk}"
BUILD_DIR="${HYPSEUS_IOS_BUILD_DIR:-$REPO_ROOT/build-ios}"

if ! docker volume inspect "$SDK_VOLUME" >/dev/null 2>&1; then
  echo "error: Docker volume '$SDK_VOLUME' not found; the extracted iOS SDK is missing." >&2
  exit 1
fi

mkdir -p "$BUILD_DIR"

docker run --rm \
  -v "$SDK_VOLUME:/root/.iosbox" \
  -v "$REPO_ROOT:/proj" \
  "$IMAGE" sh -lc '
    set -eu
    export PATH=/root/.iosbox/shims:$PATH
    mkdir -p /proj/build-ios/toolchain
    cp /root/.iosbox/shims/clang /proj/build-ios/toolchain/clang
    cp /root/.iosbox/shims/clang /proj/build-ios/toolchain/clang++
    sed -i "s#/usr/bin/clang #/usr/bin/clang++ #" /proj/build-ios/toolchain/clang++
    sed -i "s#exec /usr/bin/clang \"\$@\"#exec /usr/bin/clang++ \"\$@\"#" /proj/build-ios/toolchain/clang++
    chmod +x /proj/build-ios/toolchain/clang /proj/build-ios/toolchain/clang++

    cmake -S /proj/src -B /proj/build-ios -G Ninja \
      -DCMAKE_TOOLCHAIN_FILE=/proj/src/cmake/toolchains/ios-arm64.cmake \
      -DCMAKE_BUILD_TYPE=Release
    cmake --build /proj/build-ios --target hypseus -j "$(nproc)"
  '

# iosbox containers write as root; hand the bind-mounted output back before packaging.
docker run --rm -v "$REPO_ROOT:/proj" alpine sh -c "chown -R $(id -u):$(id -g) /proj/build-ios /proj/flutter_app 2>/dev/null || true"

DYLIB="$BUILD_DIR/libhypseus.dylib"
if [ ! -f "$DYLIB" ]; then
  echo "error: expected $DYLIB was not produced" >&2
  exit 1
fi

"$REPO_ROOT/tools/package-ios-framework.sh" "$DYLIB"
