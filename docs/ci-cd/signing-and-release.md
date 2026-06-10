# Signing & release model

## Purpose

How OMW signs and ships release builds for iOS (TestFlight) and Android (Play
Internal), and the inventory of CI secrets **by name only**. Read this before
wiring a release job. The deep platform references are
`.claude/reference/ios-release-gitlab-ci.md` and
`.claude/reference/android-release-gitlab-ci.md`. Secret *values* live in the
team vault and `.agents/execution-notes/phase-10-release-checklist.md` — this
file contains none.

---

## The core asymmetry: iOS has two trust roots, Android has one + a self-owned key

This is the load-bearing distinction. Do not mirror the iOS structure onto
Android blindly.

| Layer | iOS | Android |
|---|---|---|
| Signing identity | Apple-issued **distribution certificate** + Apple-issued **provisioning profile** | **Self-generated** keystore (`.jks`) + `key.properties` |
| Distribution credential | App Store Connect API key (`.p8`) | Google Play **service-account JSON** |
| Identity rotation | cert rotates on Apple's ~1-year schedule; profile regenerates on any cert change | keystore **rotates never** (or only via Play App Signing's key-upgrade flow); service-account key rotates on your schedule |
| "Linked to the repo" means | `DEVELOPMENT_TEAM` in `project.pbxproj` + cert imported to the CI keychain | `signingConfigs.release` in `android/app/build.gradle.kts` + `key.properties` materialised from a CI file variable |
| Integrity attestation | App Attest / DeviceCheck (automatic; no key ingested into CI) | **Play Integrity** — requires the Play App Signing upload-key SHA-256 copied into Firebase App Check's Android config |
| Upload from CI | App Store Connect API key → TestFlight | `fastlane supply --track internal` with the service-account JSON |

---

## iOS release flow (`ios-testflight`, macOS runner, on tag)

1. Materialise gitignored Firebase config + the Maps key into
   `ios/Flutter/Local.xcconfig`.
2. `scripts/ci/ios_prepare_signing.sh` — base64-decode the `.p12` and
   `.mobileprovision` (they contain null bytes; see the transport rule below),
   import the cert into a throwaway keychain, install the profile.
3. `flutter pub get` → `pod install`.
4. `scripts/ios_package_ipa.sh "$CI_PIPELINE_IID"` — build the signed `.ipa`
   with the pipeline counter as `CFBundleVersion`.
5. `scripts/ci/ios_upload_testflight.sh` — upload to TestFlight via the App Store
   Connect API key.

App Store metadata + screenshots are managed under `ios/fastlane/metadata/` and
`ios/fastlane/screenshots/`.

## Android release flow (`android-internal`, Linux runner, on tag — currently gated)

`android-internal` is gated behind `$ANDROID_RELEASE_ENABLED == "true"` (Android
is deferred). When enabled:

1. `scripts/ci/android_prepare_signing.sh` — materialise `key.properties` +
   keystore from CI variables.
2. `flutter build appbundle --release --build-number="$CI_PIPELINE_IID"`.
3. `fastlane supply --track internal --aab … --json_key "$GOOGLE_PLAY_SERVICE_ACCOUNT_JSON" --package_name org.omw.omw`.

---

## The null-byte transport rule

Binary signing material — the iOS `.p12` and `.mobileprovision`, the Android
`.jks` — contains null bytes, which most secret stores (including GitLab
file-type variables) reject. So they are stored **base64-encoded** and decoded
back to real bytes inside the job. The `*_prepare_signing.sh` scripts handle the
decode. A subtlety the iOS script documents: BSD `mktemp` appends a random
suffix *after* the template, so `security import` can't sniff the format from the
extension — the script uses a temp directory with canonical filenames
(`dist.p12`, `app.mobileprovision`) instead.

---

## CI secret inventory — NAMES ONLY

These are the CI/CD variable **names** the pipeline reads. **Values are never in
the repo** — they live in the team vault and
`.agents/execution-notes/phase-10-release-checklist.md`. "File" type means the
runner writes the value to a temp file and exposes the path.

| Variable | Type | Used by | Note |
|---|---|---|---|
| `APPLE_TEAM_ID` | string | `ios-testflight` | 10-char Apple team id |
| `APP_STORE_CONNECT_API_KEY_ID` | string | `ios-testflight` | |
| `APP_STORE_CONNECT_ISSUER_ID` | string | `ios-testflight` | UUID |
| `APP_STORE_CONNECT_API_KEY_CONTENT` | file | `ios-testflight` | `.p8` content → `~/.appstoreconnect/private_keys/` |
| `APPLE_DIST_CERT_P12_BASE64` | file | `ios-testflight` | base64 of `.p12` (null-byte rule) |
| `APPLE_DIST_CERT_PASSWORD` | string | `ios-testflight` | |
| `APPLE_PROVISIONING_PROFILE_BASE64` | file | `ios-testflight` | base64 of `.mobileprovision` |
| `ANDROID_KEYSTORE_FILE` | file | `android-internal` | `.jks` / `.keystore` content |
| `ANDROID_KEYSTORE_PASSWORD` | string | `android-internal` | |
| `ANDROID_KEY_PASSWORD` | string | `android-internal` | per-key password |
| `ANDROID_KEY_ALIAS` | string | `android-internal` | |
| `GOOGLE_PLAY_SERVICE_ACCOUNT_JSON` | file | `android-internal` | for `fastlane supply` |
| `PLAY_INTEGRITY_API_KEY` | string | build step | minted in Play Console |
| `FIREBASE_TOKEN` | string | `functions-deploy` | output of `firebase login:ci` — see [firebase-auth-in-ci.md](firebase-auth-in-ci.md) |
| `GOOGLE_MAPS_IOS_API_KEY` / `MAPS_IOS_KEY` | string | `ios-testflight` | URL-restricted |
| `GOOGLE_MAPS_ANDROID_API_KEY` | string | `android-internal` | URL-restricted |
| `FIREBASE_OPTIONS_DART` | file | `check`, `integration`, `ios-testflight` | gitignored `firebase_options.dart` |
| `FIREBASE_IOS_PLIST` | file | `integration`, `ios-testflight` | gitignored `GoogleService-Info.plist` |
| `ADMIN_UIDS` | string | `functions-deploy` | comma-separated Auth uids |

When recreating on another CI, configure each variable with the same name and
the matching type (string vs file), apply protection so file/cert secrets are
only available on protected branches and tags, and feed them to the
`scripts/ci/*.sh` scripts unchanged.

For the local (non-CI) variant of release signing on a USB iPhone, see
[local-release-signing.md](local-release-signing.md).
