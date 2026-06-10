# CI/CD pipeline architecture (vendor-neutral)

## Purpose

A portable description of OMW's release pipeline. OMW currently runs on GitLab
CI, but nothing about the pipeline's *shape* is GitLab-specific — this document
states each concern as an abstract contract, then maps it to GitLab, GitHub
Actions, Bitrise, and Codemagic so you can stand the pipeline up on whichever CI
you choose. The GitLab-specific reference is
`.claude/reference/gitlab-ci-pipeline.md`; the signing details are in
[signing-and-release.md](signing-and-release.md); secret *values* live in the
team vault and `.agents/execution-notes/phase-10-release-checklist.md`, never in
this file.

The source of truth for the current implementation is the YAML under
`.gitlab/ci/` and the shell scripts under `scripts/ci/` — read those alongside
this doc.

---

## Pipeline shape

Three stages run in order; jobs within a stage run in parallel when their
triggers match.

| Stage | Jobs | Trigger | Purpose |
|---|---|---|---|
| **check** | `check`, `check-functions`, `integration` | every MR/PR + push to default branch | Analyze, test, and lint the Flutter app and the Cloud Functions, plus run integration tests against the Firebase emulator. All three gate the pipeline. |
| **release** | `ios-testflight`, `android-internal` | a version tag (`v*.*.*`) | Build and upload signed release artifacts. |
| **deploy** | `functions-deploy` | push to default branch (after `check` + `check-functions` pass) | Deploy Cloud Functions + Firestore rules + indexes. |

The three check-stage jobs in detail:

- **`check`** — `flutter pub get` → `flutter analyze` → `flutter test --coverage`
  → `coverage_gate.sh` → `index_lint.sh`. Runs on a Linux container with Flutter
  pre-installed.
- **`check-functions`** — `npm ci` → `npm run build` (`tsc`) → `npm test`. Split
  out from `check` because the Flutter container has no `npm`/Node on PATH. Runs
  on a Node container.
- **`integration`** — Dart `integration_test/` flows against a live
  auth+firestore+functions emulator. **Must run on macOS** because the binding
  needs an iOS simulator to pump.

---

## The abstract contracts, mapped to each vendor

### 1. Trigger semantics

| Contract | GitLab | GitHub Actions | Bitrise | Codemagic |
|---|---|---|---|---|
| Run on every change proposal | `rules: if $CI_PIPELINE_SOURCE == "merge_request_event"` | `on: pull_request` | PR trigger | `triggering.events: [pull_request]` |
| Run on push to the main line | `rules: if $CI_COMMIT_BRANCH == "main"` | `on: push: branches: [main]` | push trigger on `main` | `triggering.branch_patterns: main` |
| Release only on a version tag | `rules: if $CI_COMMIT_TAG =~ /^v\d+\.\d+\.\d+/` | `on: push: tags: ['v*.*.*']` | tag trigger `v*.*.*` | `triggering.tag_patterns: 'v*.*.*'` |

### 2. Build number (must be a monotonic integer)

The iOS and Android builds need an ever-increasing integer for
`CFBundleVersion` / `versionCode`. OMW uses the CI pipeline counter.

| Contract | GitLab | GitHub Actions | Bitrise | Codemagic |
|---|---|---|---|---|
| Monotonic build number | `$CI_PIPELINE_IID` | `${{ github.run_number }}` | `$BITRISE_BUILD_NUMBER` | `$BUILD_NUMBER` (or `$PROJECT_BUILD_NUMBER`) |

It is passed to Flutter as `--build-number="$CI_PIPELINE_IID"` (Android) and via
`scripts/ios_package_ipa.sh "$CI_PIPELINE_IID"` (iOS).

### 3. Secret injection — two shapes

OMW needs both *string* secrets (passwords, ids) and *file* secrets (certs,
profiles, service-account JSON). Every CI exposes both, but the mechanics differ.

| Contract | GitLab | GitHub Actions | Bitrise | Codemagic |
|---|---|---|---|---|
| Masked string secret | masked CI/CD variable | `secrets.*` | secret env var | encrypted env var |
| File secret | **file-type** variable → runner writes a temp file, exposes the *path* | base64 secret → `echo \| base64 -d > file` in a step | Generic File Storage → downloaded to `$BITRISEIO_*` path | encrypted env var holding base64 → decode in a step |
| Protected (tags/protected branches only) | "Protected" flag | environment protection rules | — (gate in workflow) | — (gate in workflow) |

> **Null-byte transport rule (applies on every vendor):** binary signing
> material — the iOS `.p12` and `.mobileprovision`, the Android `.jks` — contains
> null bytes. GitLab file-type variables (and most secret stores) reject null
> bytes, so these are stored **base64-encoded** and decoded back to real bytes at
> job time. `scripts/ci/ios_prepare_signing.sh` and
> `scripts/ci/android_prepare_signing.sh` already do this decode; reuse them.

### 4. Runner OS

| Job | Required OS | Why |
|---|---|---|
| `check`, `check-functions`, `functions-deploy`, `android-internal` | Linux container | Cheap, fast, unlimited. |
| `ios-testflight`, `integration` | **macOS** | `xcodebuild`, code-signing, and the iOS simulator require Apple hardware. **This is a hard constraint on every CI vendor — Apple's licence forbids Xcode in Linux/Windows containers, and there is no emulation path.** Self-hosted macOS or the vendor's macOS runners (GitLab `saas-macos-*`, GitHub `macos-*`, Bitrise/Codemagic macOS stacks) are the only options. |

Container images currently used: `ghcr.io/cirruslabs/flutter:3.41.6` for the
Flutter Linux jobs, `node:22` for the Node jobs. (The Cirrus Labs images moved
from Docker Hub to GHCR; pin the GHCR mirror.)

### 5. Caching

Cache keys are derived from lockfile hashes so the cache invalidates when
dependencies change.

| Job | Cache | Vendor mapping |
|---|---|---|
| `check` | `.pub-cache/` | GitLab `cache:`, GHA `actions/cache`, Bitrise cache steps, Codemagic `cache.cache_paths` |
| `check-functions` / `functions-deploy` | `functions/node_modules/` | same |
| `ios-testflight` / `integration` | `ios/Pods/`, `.pub-cache/` | same. **Do not cache provisioning profiles** — stale profile cache is a known "No profiles found" failure source. |
| `android-internal` | `.pub-cache/`, `.gradle/caches/`, `.gradle/wrapper/` | same |

### 6. Artifacts

| Job | Artifact | Retention |
|---|---|---|
| `check` | `coverage/lcov.info` | 1 week |
| `integration` | `firebase-debug.log`, `firestore-debug.log`, `functions-debug.log` (on failure) | 1 week |
| `ios-testflight` | `build/ios/ipa/*.ipa` | 1 month |
| `android-internal` | `build/app/outputs/bundle/release/*.aab` | 1 month |

Every CI has an "upload artifact" primitive (GitLab `artifacts:`, GHA
`actions/upload-artifact`, Bitrise deploy-to-artifacts, Codemagic `artifacts:`).

---

## The portable boundary: `scripts/ci/*.sh`

The single most important fact for porting this pipeline: **the logic is in
portable bash, not in the YAML.** Each script reads only environment variables
and is CI-agnostic — point any vendor's job at the same env vars and the scripts
run unchanged. The YAML's only job is to set those env vars and call the scripts.

| Script | Env-var contract (names only — values from the vault) | Does |
|---|---|---|
| `scripts/ci/ios_prepare_signing.sh` | `APPLE_DIST_CERT_P12_BASE64`, `APPLE_DIST_CERT_PASSWORD`, `APPLE_PROVISIONING_PROFILE_BASE64` | Decodes base64 → imports cert into a throwaway keychain → installs the provisioning profile. |
| `scripts/ios_package_ipa.sh` | `$1` = build number; reads Maps key from `ios/Flutter/Local.xcconfig` | `flutter build ipa` with the right build number + signing. |
| `scripts/ci/ios_upload_testflight.sh` | `APP_STORE_CONNECT_API_KEY_ID`, `APP_STORE_CONNECT_ISSUER_ID`, `APP_STORE_CONNECT_API_KEY_CONTENT` | Uploads the `.ipa` to TestFlight via the App Store Connect API key. |
| `scripts/ci/android_prepare_signing.sh` | `ANDROID_KEYSTORE_FILE`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_PASSWORD`, `ANDROID_KEY_ALIAS` | Materialises `key.properties` + keystore for the Gradle release signing config. |
| `scripts/coverage_gate.sh` | reads `coverage/lcov.info` | Fails if coverage is below threshold (excludes `*.g.dart`/`*.freezed.dart`). |
| `scripts/index_lint.sh` | — | Fails if a composite query lacks an index. |

To port: recreate the trigger rules and the env-var wiring in your CI's syntax,
then call these scripts. Do not re-implement the signing/upload logic.

---

## Reproducing the pipeline locally

**Linux jobs** (`check`, `check-functions`, `android-internal`,
`functions-deploy`): run the job's script block inside the same image, e.g.
`docker run -it --rm -v "$PWD":/src -w /src ghcr.io/cirruslabs/flutter:3.41.6 bash`,
then paste the `script:` steps. The `gitlab-ci-local` CLI can also parse and run
GitLab jobs in Docker.

**macOS jobs** (`ios-testflight`, `integration`): **cannot run in a container** —
Apple does not allow Xcode in Docker. Reproduce on a developer Mac with the same
FVM-pinned Flutter and matching Xcode, exporting the same env vars into the
shell. Use a throwaway keychain (`security create-keychain`) so test certs don't
pollute your login keychain.

For `integration` specifically:

```bash
export PATH="/opt/homebrew/opt/openjdk/bin:$PATH"   # firestore emulator needs java
cd functions && npm run build && cd ..              # build callables
xcrun simctl boot <SIM_UDID>                         # or use any booted iPhone sim
firebase emulators:exec --project omw-ec087 \
  --only auth,firestore,functions \
  "flutter test integration_test/ -d <SIM_UDID> --tags emulator --dart-define=USE_FIREBASE_EMULATOR=true"
```

> Firebase authentication inside CI has a specific failure mode worth reading
> before your first deploy: see [firebase-auth-in-ci.md](firebase-auth-in-ci.md).
