# Retro-Bluth App Store release runbook

This document is the operational path for shipping the iPadOS app. It is
adapted from the Retro-C64 release notes and narrowed to this repository.

## Fixed release facts

- App name: **Retro-Bluth**
- Bundle ID: `com.crownparkcomputing.retrobluth`
- Version in `flutter_app/pubspec.yaml`: `1.0.0+1`
- Minimum iOS/iPadOS target currently configured: 13.0
- Encryption answer: standard/exempt only (`ITSAppUsesNonExemptEncryption=false`)
- Network use: none in the app code; no account system, analytics, ads, or
  tracking. Verify again before each release if dependencies change.

A bundle ID can never be changed after the App Store Connect app record is
created, so confirm the record before the first upload.

## One-time Apple setup

In the Apple Developer portal:

1. Create an App ID for `com.crownparkcomputing.retrobluth`.
2. Create an Apple Distribution certificate if the account does not already
   have one.
3. Create an App Store provisioning profile for that App ID and certificate.
4. Create an App Store Connect API key (`AuthKey_KEYID.p8`) and record its key
   ID and issuer ID.

In App Store Connect, create the app record and complete the account-level
requirements that are not represented in this repository:

| Item | Notes |
|---|---|
| Pricing | A new app has no price schedule. Free is still an explicit `0` price schedule. |
| App Privacy | Web UI only. Expected answer for current code: no data collected. |
| Age rating | Complete the current questionnaire. |
| Categories | Primary category is required. Games/Entertainment is the likely fit. |
| Availability | Choose territories. |
| Privacy policy URL | Required even when no data is collected. |
| Support URL | Required for each version. |

Do not submit commercial laserdisc video, ROMs, or copyrighted game assets.
Review materials should use the included original demo disc or user-supplied
test content whose rights are clear.

## GitHub Actions secrets

`.github/workflows/ios-release.yml` expects these repository secrets:

- `APPLE_TEAM_ID` — ten-character Apple team ID.
- `APPSTORE_CERT_BASE64` — base64-encoded Apple Distribution `.p12`.
- `APPSTORE_CERT_PASSWORD` — password for that `.p12`.
- `APPSTORE_PROFILE_BASE64` — base64-encoded App Store `.mobileprovision`.
- `APPSTORE_PROFILE_NAME` — exact provisioning profile name.
- `APPSTORE_CONNECT_KEY_ID` — App Store Connect API key ID.
- `APPSTORE_CONNECT_ISSUER_ID` — App Store Connect issuer ID.
- `APPSTORE_CONNECT_API_KEY_BASE64` — base64-encoded `AuthKey_<keyid>.p8`.

If OpenSSL 3 exports a `.p12` that macOS cannot import, re-export it with the
legacy algorithms Apple expects:

```sh
openssl pkcs12 -export -keypbe PBE-SHA1-3DES -certpbe PBE-SHA1-3DES -macalg sha1 ...
```

## CI release path

The workflow has two jobs:

1. `analyze` on Ubuntu: runs Flutter analysis.
2. `ipa` on macOS: builds `hypseus.framework` from source with Xcode, imports
   signing material, builds a release archive, exports
   an App Store IPA, validates the bundle layout/signature, uploads an
   artifact, and optionally uploads to App Store Connect.

Run it manually without uploading:

```text
Actions → iOS Release → Run workflow → upload=false
```

Run it manually and upload:

```text
Actions → iOS Release → Run workflow → upload=true
```

Pushing a tag matching `ios-v*` also uploads. Before every upload, bump the
build number in `flutter_app/pubspec.yaml` (`1.0.0+N`). Prefer the highest
build number shown in App Store Connect over trusting the local file, because
uploads from another machine are invisible locally.

The workflow deliberately treats signing as a CI-local, machine-specific
change. It edits `project.pbxproj` in the runner workspace, archives, exports,
then restores the original file. Do not commit manual signing settings to
`main`; keeping automatic signing in the project preserves local/Xcode Cloud
compatibility.

## Manual macOS fallback

On a Mac with Xcode and the signing material installed:

```sh
tools/build-ios-core-macos.sh
cd flutter_app
flutter config --enable-swift-package-manager
flutter pub get
flutter build ios --release --no-codesign

xcodebuild archive \
  -workspace ios/Runner.xcworkspace \
  -scheme Runner \
  -configuration Release \
  -destination 'generic/platform=iOS' \
  -archivePath build/ios/archive/Runner.xcarchive \
  DEVELOPMENT_TEAM='<TEAMID>'

xcodebuild -exportArchive \
  -archivePath build/ios/archive/Runner.xcarchive \
  -exportOptionsPlist ExportOptions.plist \
  -exportPath build/ios/ipa

xcrun altool --upload-app -f build/ios/ipa/*.ipa -t ios \
  --apiKey "$ASC_KEY_ID" --apiIssuer "$ASC_ISSUER_ID"
```

`ExportOptions.plist` is machine-specific and should not be committed. Use
`method=app-store-connect`, manual signing, the exact distribution certificate,
and the exact provisioning profile for `com.crownparkcomputing.retrobluth`.

## Validate the IPA before upload

```sh
cd "$(mktemp -d)"
unzip -q /path/to/retrobluth.ipa
app=Payload/Runner.app

ls "$app/Frameworks/"
codesign --verify --deep --strict "$app"
codesign -dvv "$app" 2>&1 | grep Authority
plutil -p "$app/Info.plist" | grep -E 'CFBundleVersion|MinimumOS|Usage|Encryption'
test -x "$app/Frameworks/hypseus.framework/hypseus"
```

Expected framework layout includes framework bundles only — in particular no
bare `.dylib` directly under `Frameworks/`. A bare dylib can cause Apple's
misleading SwiftSupport validation errors.

## Screenshots and metadata

Because the current Xcode project is universal (`TARGETED_DEVICE_FAMILY=1,2`),
App Store Connect will normally require both phone and iPad screenshot sizes:
approximately 1290×2796/1320×2868 for 6.7-inch class phones and 2064×2752 for
13-inch iPad. If the product decision is iPad-only, change the target family to
`2` before release and reassess screenshot requirements.

Suggested review note: the app includes a small original demo disc for testing
and does not bundle commercial arcade game footage or ROMs. Explain how to add
test content through the Files app if review needs more than the demo.

## Triage table

| Symptom | Likely cause |
|---|---|
| `90426` SwiftSupport missing | Bare `.dylib` in `Frameworks/` or damaged Mach-O metadata; package as `.framework` instead. |
| `90683` missing purpose string | A linked framework is enough; usage is irrelevant. Keep Bluetooth/controller purpose strings. |
| `STATE_ERROR.ENTITY_STATE_INVALID` on submit | Often an account-level gate such as pricing or App Privacy, not the build. |
| `errSecInternalComponent` | Locked keychain or duplicate certificate earlier in keychain search list; rarely a bad certificate. |
| `does not support provisioning profiles` | Signing overrides passed globally to xcodebuild and applied to SwiftPM/Pod targets. Sign only the app target. |
| `No profiles for ... were found` | Automatic signing has no Apple ID or is looking for a development profile. Use manual release signing. |
| duplicate build number | Someone else uploaded a build. Read App Store Connect, then bump `+N`. |
| `The specified pre-release build could not be added` | Can mean version mismatch, but also an internal-only TestFlight build. Check build audience before changing versions. |

Never rewrite Mach-O load commands to “fix” validation. Rebuild the framework
cleanly instead.
