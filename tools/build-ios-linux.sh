#!/usr/bin/env bash
# Build the Retro-Bluth debug IPA on Linux with mobaiapp/iosbox.
#
# Output: flutter_app/build/iosbox/Runner.ipa (unsigned; MobAI signs when
# installing to a device). App Store distribution still requires the macOS CI
# job/Xcode archive path documented in doc/APP_STORE_RELEASE.md.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
FLUTTER_APP="$REPO_ROOT/flutter_app"
DEFAULT_IOSBOX_IMAGE="mobaiapp/iosbox:latest"
if docker image inspect iosbox-retrobluth:latest >/dev/null 2>&1; then
  DEFAULT_IOSBOX_IMAGE="iosbox-retrobluth:latest"
fi
IMAGE="${IOSBOX_IMAGE:-$DEFAULT_IOSBOX_IMAGE}"
SDK_VOLUME="${IOSBOX_SDK_VOLUME:-iosbox-sdk}"
PUB_VOLUME="${IOSBOX_PUB_VOLUME:-iosbox-pubcache}"
SWIFT_VOLUME="${IOSBOX_SWIFT_VOLUME:-iosbox-swift-cache-retrobluth}"
NATIVE_VOLUME="${IOSBOX_NATIVE_VOLUME:-iosbox-native-cache-retrobluth}"

if [ "${SKIP_CORE:-0}" != "1" ]; then
  "$REPO_ROOT/tools/build-ios-core.sh"
fi

CORE_FRAMEWORK="$FLUTTER_APP/ios/Frameworks/hypseus.framework"
if [ ! -x "$CORE_FRAMEWORK/hypseus" ]; then
  echo "error: missing $CORE_FRAMEWORK/hypseus (run tools/build-ios-core.sh)" >&2
  exit 1
fi

for volume in "$PUB_VOLUME" "$SWIFT_VOLUME" "$NATIVE_VOLUME"; do
  docker volume create "$volume" >/dev/null
done

docker run --rm \
  -v "$SDK_VOLUME:/root/.iosbox" \
  -v "$PUB_VOLUME:/root/.pub-cache" \
  -v "$SWIFT_VOLUME:/root/.cache/org.swift.swiftpm" \
  -v "$NATIVE_VOLUME:/tmp/iosbox-native-build" \
  -v "$REPO_ROOT:/proj" \
  "$IMAGE" iosbox build /proj/flutter_app

# iosbox links SwiftPM binary frameworks but does not embed them in the .app.
# Insert hypseus.framework into the payload and refresh the zip deterministically.
python3 - "$REPO_ROOT" <<'PY'
import os
import sys
import shutil
import stat
import tempfile
import zipfile
from pathlib import Path

repo = Path(sys.argv[1]).resolve()
ipa = repo / "flutter_app" / "build" / "iosbox" / "Runner.ipa"
framework = repo / "flutter_app" / "ios" / "Frameworks" / "hypseus.framework"
if not ipa.exists():
    raise SystemExit(f"error: expected IPA missing: {ipa}")
if not (framework / "hypseus").exists():
    raise SystemExit(f"error: framework missing: {framework}")

with tempfile.TemporaryDirectory() as tmp:
    tmpdir = Path(tmp)
    with zipfile.ZipFile(ipa) as zin:
        zin.extractall(tmpdir)
    app = tmpdir / "Payload" / "Runner.app"
    if not app.is_dir():
        raise SystemExit("error: Payload/Runner.app missing in iosbox IPA")
    # The Linux-hosted gen_snapshot cannot emit LC_BUILD_VERSION; inject it so
    # installd accepts the AOT dylib (mach-o header has zero padding to 16K).
    appbin = app / "Frameworks" / "App.framework" / "App"
    if appbin.exists():
        blob = bytearray(appbin.read_bytes())
        import struct as _st
        magic, = _st.unpack("<I", blob[:4])
        if magic == 0xFEEDFACF:
            ncmds_off, sizeofcmds_off = 16, 20
            ncmds, = _st.unpack("<I", blob[ncmds_off:ncmds_off+4])
            sizeofcmds, = _st.unpack("<I", blob[sizeofcmds_off:sizeofcmds_off+4])
            end = 32 + sizeofcmds
            has_build_version = False
            off = 32
            for _ in range(ncmds):
                cmd, size = _st.unpack("<II", blob[off:off+8])
                if cmd == 0x32:
                    has_build_version = True
                    break
                off += size
            if not has_build_version:
                # LC_BUILD_VERSION: platform iOS(2), minos 13.0, sdk 16.0, ntools 0
                blob[end:end+24] = _st.pack("<IIIIII", 0x32, 24, 2, 13 << 16, 16 << 16, 0)
                blob[ncmds_off:ncmds_off+4] = _st.pack("<I", ncmds + 1)
                blob[sizeofcmds_off:sizeofcmds_off+4] = _st.pack("<I", sizeofcmds + 24)
                appbin.write_bytes(bytes(blob))
                print("injected LC_BUILD_VERSION into App.framework/App")

    dst = app / "Frameworks" / "hypseus.framework"
    if dst.exists():
        shutil.rmtree(dst)
    dst.parent.mkdir(parents=True, exist_ok=True)
    shutil.copytree(framework, dst, symlinks=True)

    newipa = ipa.with_suffix(".ipa.new")
    with zipfile.ZipFile(newipa, "w", zipfile.ZIP_DEFLATED) as zout:
        for path in sorted(tmpdir.rglob("*")):
            rel = path.relative_to(tmpdir).as_posix()
            if path.is_dir():
                continue
            info = zipfile.ZipInfo(rel)
            info.compress_type = zipfile.ZIP_DEFLATED
            mode = stat.S_IMODE(path.stat().st_mode)
            info.external_attr = mode << 16
            with path.open("rb") as handle:
                zout.writestr(info, handle.read())
    os.replace(newipa, ipa)

print(f"embedded hypseus.framework in {ipa}")
PY

# Container output is root-owned; make it convenient to archive locally.
docker run --rm -v "$REPO_ROOT:/proj" alpine sh -c \
  "chown -R $(id -u):$(id -g) /proj/flutter_app/build /proj/flutter_app/.dart_tool /proj/plugins/hypseus_bridge 2>/dev/null || true" \
  >/dev/null 2>&1 || true

ls -lh "$FLUTTER_APP/build/iosbox/Runner.ipa"
