# Onboarding — from clone to running app

## Purpose

The single authoritative path from a fresh `git clone` to a running OMW app,
the local emulator, and a green test suite. Read this first. Everything here is
self-contained in the repo except the clearly-labelled secrets you must obtain
from the team secret vault.

Target: a productive local environment in about 30 minutes.

---

## 1. Prerequisites

Install these once on your machine:

| Tool | Version | Why |
|---|---|---|
| **FVM** (Flutter Version Management) | latest | Pins Flutter to the exact version CI uses. The pin is `.fvmrc` → Flutter `3.41.6`. Install: `dart pub global activate fvm` or `brew install fvm`. |
| **Xcode** | matching the CI macOS runner | iOS builds, the iOS simulator, and CocoaPods. Mandatory on macOS for any iOS work — Apple's licence forbids `xcodebuild` off Apple hardware. |
| **Android Studio + SDK** | latest stable | Android builds and the Android emulator. |
| **Node.js** | **22** | Cloud Functions (TypeScript) build/deploy. CI uses `node:22`; match it. |
| **firebase-tools** | `^13` | The Firebase CLI — emulator suite + deploys. `npm i -g firebase-tools@^13`. |
| **JDK** | **17+** | The Firestore emulator is a Java process. `brew install openjdk` on macOS. |
| **CocoaPods** | 1.16+ | iOS native dependency resolution (`pod install`). |

> **Always use `fvm flutter` / `fvm dart`, never bare `flutter` / `dart`.** This
> guarantees you resolve the same SDK as CI. If a command in any doc shows bare
> `flutter`, prefix it with `fvm`.

---

## 2. First-time setup

```bash
fvm install                      # installs Flutter 3.41.6 per .fvmrc
fvm flutter pub get              # Dart/Flutter dependencies
cd functions && npm install && cd ..   # Cloud Functions dependencies
```

---

## 3. Obtain the gitignored configuration

A few config files are intentionally kept out of git (they carry project
identifiers or per-machine settings). Get them from the **team secret vault**
and place them at these paths — **the files are named here; their contents are
never in this repo**:

| File | Path | Gitignored at | Needed for |
|---|---|---|---|
| Firebase client config (Dart) | `lib/firebase_options.dart` | `.gitignore` (`lib/firebase_options.dart`) | Every run — imported by `lib/main.dart` |
| Firebase iOS config | `ios/Runner/GoogleService-Info.plist` | `.gitignore` (`ios/Runner/GoogleService-Info.plist`) | Native iOS builds |
| Maps key (iOS) | `ios/Flutter/Local.xcconfig` (one line: `MAPS_IOS_KEY=<key>`) | `.gitignore` (`ios/Flutter/Local.xcconfig`) | Map tiles on iOS |
| Functions env | `functions/.env` (e.g. `ADMIN_UIDS=<uids>`) | not committed | Seeding / admin callables |

Without the maps key the app still runs, but map tiles render blank.

---

## 4. Run against the real `omw-ec087` Firebase project

```bash
fvm flutter run                          # default device
fvm flutter run -d "iPhone 15 Pro"       # iOS simulator
fvm flutter run -d emulator-5554         # Android emulator
```

This talks to the live `omw-ec087` backend. See
[architecture/firebase-project.md](architecture/firebase-project.md) for what
that project is.

---

## 5. Run against the local Firebase Emulator Suite

```bash
# 1. Boot the emulator suite.
#    The project id MUST be omw-ec087 — see the warning below.
firebase emulators:start --only auth,firestore,functions,ui --project omw-ec087

# 2. In a second shell, seed reference data into the running emulator.
cd functions && npm run seed:emulator && cd ..

# 3. In a third shell, launch the app wired to the emulator.
fvm flutter run --dart-define=USE_FIREBASE_EMULATOR=true
```

> ⚠️ **The emulator project id MUST be `omw-ec087` — never `demo-omw`.** Cloud
> Functions callable URLs embed the project id as a path component
> (`/<project>/us-central1/<callable>`), and the Flutter client reads its
> project id from `lib/firebase_options.dart`. Boot the emulator under any other
> id and every callable invocation returns `not-found` on the client. This is a
> silent, confusing failure — do not use a placeholder project id here.

- Emulator UI: <http://localhost:4000> · Firestore `:8080` · Auth `:9099` ·
  Functions `:5001`.
- The Android emulator reaches the host via `10.0.2.2` — handled in
  `lib/main.dart`.
- Editing `firestore/firestore.rules` while the emulator runs does **not**
  hot-reload the rules — restart the suite to pick up on-disk changes.

The Cloud Functions build/deploy/seed flow is documented in
[`functions/README.md`](../functions/README.md).

---

## 6. Quality gates (run before every push)

```bash
fvm dart format lib/ test/
fvm flutter analyze
fvm flutter test
fvm flutter test --coverage          # coverage gate: >80% core/, >60% overall

cd functions && npm run build && cd ..   # tsc typecheck for Cloud Functions
```

---

## 7. Where to go next

- **Understand the system** → [architecture/overview.md](architecture/overview.md)
- **Stand up your own CI/CD** → [ci-cd/pipeline-architecture.md](ci-cd/pipeline-architecture.md)
- **Operational runbooks** (App Check, permissions, auth providers, observability, DNS)
  → the [operations/](operations/) directory
- **Project history / where things stand** → [history.md](history.md)
- **Agent conventions** (code style, layering, the canonical schema) → the
  repo-root `CLAUDE.md` and `.claude/reference/`.
