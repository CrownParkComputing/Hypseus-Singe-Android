# iPadOS build notes

Retro-Bluth for iPadOS is a Flutter shell around the Hypseus Singe core. The
core is cross-compiled as `hypseus.framework`, embedded in the app, loaded by
the Swift `hypseus_bridge` plugin, and started on a worker thread. Flutter owns
`UIApplicationMain`; the bridge calls SDL's `SDL_SetMainReady` entry point
before starting Hypseus.

## Repository layout

- `src/` — Hypseus Singe core and CMake build.
- `tools/build-ios-core.sh` — Linux/iosbox cross-build of the arm64 iOS core.
- `tools/build-ios-core-macos.sh` — Xcode/Ninja build of the release-quality core on macOS.
- `tools/package-ios-framework.sh` — shared framework and `.xcframework` packaging step.
- `tools/build-ios-linux.sh` — complete Linux debug IPA build using iosbox.
- `flutter_app/` — iPad library UI and first-run asset staging.
- `flutter_app/ios/Frameworks/hypseus.framework/` — canonical embedded core.
- `plugins/hypseus_bridge/` — Flutter plugin and SwiftPM binary wrapper.
- `.github/workflows/ios-release.yml` — macOS release IPA pipeline.

## macOS release core

CI and manual release builds must use `tools/build-ios-core-macos.sh` rather
than the Linux/iosbox core. The macOS build links with Apple's current Xcode
toolchain and writes both `flutter_app/ios/Frameworks/hypseus.framework` and
the SwiftPM `hypseus.xcframework` slice before Flutter runs.

## Local Linux debug build

Prerequisites:

1. Docker.
2. The extracted iOS SDK in the `iosbox-sdk` Docker volume.
3. The `mobaiapp/iosbox:latest` image.

Build everything:

```sh
tools/build-ios-linux.sh
```

Reuse an existing core when only Dart/Swift/UI files changed:

```sh
SKIP_CORE=1 tools/build-ios-linux.sh
```

Output:

```text
flutter_app/build/iosbox/Runner.ipa
```

This IPA is a **debug, unsigned development artifact**. It is suitable for
local device installation through MobAI, which signs during install. It is not
suitable for App Store Connect: iosbox currently has no release Dart AOT path,
and App Store distribution must be archived and signed by Xcode on macOS.

Useful verification:

```sh
unzip -l flutter_app/build/iosbox/Runner.ipa | grep 'Frameworks/hypseus.framework/hypseus'
unzip -l flutter_app/build/iosbox/Runner.ipa | grep 'flutter_assets/assets/demo_disc/Video/'
llvm-objdump --macho --exports-trie flutter_app/ios/Frameworks/hypseus.framework/hypseus \
  | grep -E '_HypseusMain|_SDL_SetMainReady'
```

## Runtime data model

At first launch the Flutter side copies bundled runtime files from Flutter
assets into application support storage:

- runtime data: `Application Support/hypseus-home/`
- included original demo disc: `Application Support/demo-disc/`

Hypseus is launched roughly as:

```text
singe vldp -framefile <framefile> -fullscreen \
  -homedir <hypseus-home> -datadir <hypseus-home> -gamepad ...
```

User-provided game packs are not bundled. `UIFileSharingEnabled` and
`LSSupportsOpeningDocumentsInPlace` are enabled, so extracted pack folders can
be copied into **Files → On My iPad → Retro-Bluth**. The Dart scanner searches
that Documents tree for framefiles whose second line references an `.m2v`,
`.mpg`, or `.mpeg` file. It detects Singe scripts or zip files with names close
to the framefile/folder name and falls back to native Daphne-style game names.

The included demo disc exists only so the emulator can be smoke-tested on a
clean install. Commercial laserdisc video/ROM content must be supplied by the
user.

## Touch controls

The bridge presents a transparent overlay window while emulation is running.
Buttons inject SDL keyboard events into the Hypseus process:

- directional pad: SDL arrow-key scancodes
- `SWORD`: space and left-control
- `START`: SDL scancode 30 (`1`)
- `COIN`: SDL scancode 34 (`5`)
- `EXIT`: `SDL_QUIT` plus Escape

Physical game controllers should still be handled by SDL. The Bluetooth usage
strings in `Runner/Info.plist` exist because controller frameworks can trigger
Apple's purpose-string validation even when the app does not explicitly scan
for Bluetooth devices.

## Common build failures

- `framework not found AudioUnit` or missing ImageIO symbols while linking the
  core: rebuild with the current `src/cmake/toolchains/ios-arm64.cmake` and do
  not reuse an old `build-ios` directory.
- `unknown argument '-z'`: an Android linker flag is being applied to iOS;
  keep the iOS conditional link logic in `src/CMakeLists.txt`.
- Missing runtime folders inside the IPA: every nested Flutter asset directory
  must be listed explicitly in `flutter_app/pubspec.yaml`.
- A Swift compile that appears stuck in `SceneDelegate.swift`: keep that file
  UIKit-only. Subclassing `FlutterSceneDelegate` is unnecessary because this
  app deliberately creates its window in `AppDelegate` and does not use the
  scene manifest.
