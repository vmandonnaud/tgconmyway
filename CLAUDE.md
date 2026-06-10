# OMW — On My Way

Cross-platform mobile app (iOS + Android) for tracking civic and social impact: people, organizations, programs, asks, fundraising campaigns, and SDG-aligned actions. Country-hub discovery with verification, reviews, points/badges, and feed/directory/leaderboard surfaces.

## Tech Stack

- **Mobile**: Flutter 3.x / Dart 3.x — single codebase for iOS and Android
- **Backend**: Firebase — **Auth** (email, Google, Apple), Cloud Firestore, Cloud Functions (TypeScript), Cloud Storage, Cloud Messaging (FCM), Remote Config, App Check, Crashlytics, Analytics
- **State**: Riverpod (with code generation)
- **Routing**: go_router
- **Local Storage**: Hive / shared_preferences (cache + offline queue)
- **CI/CD**: GitLab CI (self-hosted macOS + Linux runners) → TestFlight + Google Play Internal Testing
- **Testing**: flutter_test, mocktail, fake_cloud_firestore, integration_test, golden_toolkit
- **Tooling**: FVM (Flutter version pinning), `dart format`, `flutter analyze`, `very_good_analysis`

## Project Structure

```
omw/
├── lib/
│   ├── main.dart                  # Entry, Firebase init, ProviderScope
│   ├── app/                       # MaterialApp, theme, router, l10n
│   ├── core/                      # Shared business logic
│   │   ├── services/              # Firestore/Auth/Storage wrappers — single source of truth
│   │   ├── models/                # Freezed data classes mirroring schema
│   │   ├── repositories/          # Data access over services
│   │   └── utils/
│   ├── features/                  # Feature-first organization
│   │   ├── auth/  people/  organizations/  programs/
│   │   ├── asks/  actions/  fundraising/  country_hub/
│   │   └── notifications/  moderation/  reviews/
│   └── widgets/                   # Shared UI components
├── functions/                     # Cloud Functions (TypeScript)
│   └── src/{triggers,callable,scheduled}/
├── firestore/
│   ├── firestore.rules            # Owner/role isolation
│   ├── firestore.indexes.json
│   └── storage.rules
├── ios/  android/                 # Native projects
├── test/                          # Unit + widget tests (mirrors lib/)
├── integration_test/              # E2E against Firebase Emulator
├── assets/                        # Fonts, SDG icons, images
├── PRD.md                         # Product requirements document (repo root)
└── .claude/
    ├── schema/
    │   └── omw-v10-schema.json    # Canonical entity + relationship schema
    ├── prototype/
    │   ├── omw_app_v8.html        # Legacy/out-of-arc visual reference
    │   └── omw_app_v12.html       # CURRENT visual source of truth (v12 arc)
    ├── reference/                 # Best practices docs (read when working on specific areas)
    ├── agents/                    # Custom agent definitions
    ├── commands/                  # Slash command definitions
    └── skills/                    # MCP skill definitions
```

## Commands

```bash
# Setup
fvm install
fvm flutter pub get
cd functions && npm install && cd ..

# Run — against real omw-ec087 Firebase project
fvm flutter run                            # Default device
fvm flutter run -d "iPhone 15 Pro"         # iOS simulator
fvm flutter run -d emulator-5554           # Android emulator

# Run — against local Firebase Emulator Suite
# IMPORTANT: --project MUST be `omw-ec087` (the real project id from
# lib/firebase_options.dart), NOT `demo-omw`. Cloud Functions callable
# URLs embed the project id as a path component
# (`/<project>/us-central1/<callable>`), and the Flutter client reads
# its project id from firebase_options.dart. Running the emulator under
# a different id routes callables under the wrong path and every
# callable invocation returns `not-found` on the client.
firebase emulators:start --only auth,firestore,functions,ui --project omw-ec087
cd functions && npm run seed:emulator      # Seed emulator reference data (once per emulator session)
fvm flutter run --dart-define=USE_FIREBASE_EMULATOR=true   # App → local emulator
```

> **Note:** Editing `firestore/firestore.rules` while the emulator is running
> does **not** hot-reload the rules. Restart `firebase emulators:start` to
> pick up on-disk changes. (`npm run reload:rules` only works against the
> real Firebase project — it hits live `serviceusage.googleapis.com` to
> validate the project id and fails against a running emulator.)
> The rules-unit smoke test (`functions/test/emulator_smoke.js`) always
> reads the on-disk file, so a green smoke test does **not** prove the
> running emulator is evaluating the same rules.

```bash
# Quality — Dart
fvm dart format lib/ test/
fvm flutter analyze
fvm flutter test
fvm flutter test --coverage

# Cloud Functions
cd functions
npm run lint && npm run build
firebase deploy --only functions

# Builds
fvm flutter build ipa        # iOS archive → App Store
fvm flutter build appbundle  # Android AAB → Play Store
```

## Firebase Services & MCP

OMW uses Firebase end-to-end. **Firebase Auth** owns user identity (email/password, Google, Apple, anonymous). The schema in `.claude/schema/omw-v10-schema.json` is intentionally auth-agnostic — `Person.id` maps to the Firebase Auth `uid`, and every other entity references users via that uid.

If a Firebase MCP server is configured, prefer it for inspecting Firestore documents, security rules, and function logs. Otherwise fall back to the Firebase CLI.

## Reference Documentation

Read these documents when working on specific areas:

| Document | When to Read |
|----------|--------------|
| `docs/onboarding.md` | **Setup** — fresh-clone → running app, local emulator, tests, builds (human + agent entrypoint) |
| `docs/README.md` | Index of the `docs/` tree: architecture, CI/CD (vendor-neutral), and operational runbooks (App Check, iOS permissions, auth providers, observability, DNS) |
| `PRD.md` | Understanding requirements, features, product scope |
| `.claude/schema/omw-v10-schema.json` | **ALWAYS** consult before adding/modifying any entity, field, or relationship — canonical data model |
| `.claude/reference/v12/README.md` | **CURRENT ARC** — index for the v12 "Navigation, Maps & Action-Completion" arc: 7 indexed topic files + the 2-phase `DEPLOYMENT-PLAN.md`. Read before any v12 work. Visual source of truth for in-scope screens is `.claude/prototype/omw_app_v12.html` (NOT the v8 prototype) |
| `.claude/prototype/omw_app_v8.html` | Visual reference for legacy/out-of-arc screens; superseded by the v12 file for any v12 in-scope screen |
| `.claude/reference/flutter-best-practices.md` | Widget composition, performance, build optimization |
| `.claude/reference/riverpod-state-management.md` | Provider patterns, async state, code generation |
| `.claude/reference/firebase-auth-flows.md` | Sign-in, account linking, anonymous→permanent upgrade |
| `.claude/reference/firestore-data-modeling.md` | Collection structure, denormalization, query patterns, indexes |
| `.claude/reference/firestore-security-rules.md` | Owner isolation, role checks, field validation in rules |
| `.claude/reference/cloud-functions-patterns.md` | Triggers, callables, idempotency, cold start mitigation |
| `.claude/reference/ios-release-gitlab-ci.md` | iOS signing (manual or match), GitLab CI macOS runner, TestFlight upload via App Store Connect API, entitlements + Info.plist inventory, ATT prompt |
| `.claude/reference/android-release-gitlab-ci.md` | Android signing (`key.properties` + keystore via CI vars), GitLab CI Linux runner, Play Internal Testing via Google Play Publisher API, Play Integrity — **placeholder**, populated during Play Store pass |
| `.claude/reference/gitlab-ci-pipeline.md` | Pipeline stages, runner tags, CI variable inventory, caching strategy, how to reproduce a failed pipeline locally |
| `.claude/reference/fcm-push-notifications.md` | FCM setup, topic subscriptions, foreground/background handling |
| `.claude/reference/offline-first-patterns.md` | Hive caching, optimistic updates, conflict resolution |

## Code Conventions

### Dart / Flutter
- Max **400 lines** per file — split widgets and providers when exceeded
- Line length: 80 chars (the `dart format` default — do not override via `--page-width`); always use `fvm flutter` / `fvm dart`, never bare `flutter`
- Models: **freezed** + **json_serializable** — never hand-write `fromJson`/`toJson`
- State: **Riverpod** with code generation (`@riverpod`) for app/user data; reserve `StatefulWidget` + `setState` for ephemeral UI state (animation controllers, tab/page controllers, focus, expand/collapse) — never for data that another widget could need to read
- Routing: declare all routes in `lib/app/router.dart` with `go_router` typed routes
- Firestore query scoping follows read/write separation: **public-discovery reads** (people, organizations, programs, asks, campaigns) filter by `visibility` / `status` / geospatial predicates and are gated by security rules like `allow read: if resource.data.visibility == 'public'`; **private reads** (drafts, notifications, owned-admin lists) and **all writes** must filter by `request.auth.uid == resource.data.ownerUid`. Never skip the auth check on writes — security rules are the last line of defence, not the first
- Business logic lives in `core/services/` and `core/repositories/` — feature widgets are thin presentation layers
- Error model: let `FirebaseException` and other library exceptions propagate inside `core/services/` and `core/repositories/`; convert to `AsyncValue.error` at the provider boundary (Riverpod already surfaces errors via `AsyncValue`). Use `sealed class` domain-error types (e.g. `AuthFailure`) only for outcomes the UI must pattern-match on, not as a universal wrapper around every call
- Naming: `PascalCase` for classes/widgets, `snake_case.dart` for filenames, `lowerCamelCase` for members

### Cloud Functions (TypeScript)
- One function per file under `functions/src/{triggers|callable|scheduled}/`
- All callables **must** verify the caller is authenticated and validate input with **zod**. Use the Cloud Functions v2 modular API: `onCall((request) => { if (!request.auth) throw new HttpsError('unauthenticated', ...); })`. If `functions/package.json` pins `firebase-functions` v1 instead, the equivalent is `context.auth` on the `(data, context)` handler — pick the shape that matches the installed version
- Idempotency: deterministic doc IDs or transaction-based dedupe for triggers
- Never log PII — use structured logging via `firebase-functions/logger`

### Firestore Schema
- The schema in `.claude/schema/omw-v10-schema.json` is the **single source of truth**. Every entity, field, and relationship in the app traces back to it.
- When adding a field: update the schema first, then the freezed model, then security rules, then UI.
- Composite queries require an index — add to `firestore.indexes.json` and deploy before merging.

### UI / Design
- The HTML prototype at `.claude/prototype/omw_app_v8.html` is the visual source of truth for spacing, colors, typography (DM Sans + GT Ultra), and component shapes.
- Theme tokens (colors, radii, text styles) live in `lib/app/theme.dart` — never hardcode hex values in widgets.
- Support light and dark mode from day one.

## Logging & Observability

- **Crashlytics** for crashes and non-fatal errors (`FirebaseCrashlytics.instance.recordError`)
- **Analytics** events defined as constants in `core/analytics/events.dart`
- **Cloud Functions** structured logs via `logger.info/warn/error`
- Never log Firebase Auth tokens, email addresses, or document contents in production builds

## Testing Strategy

### Pyramid
- **Unit**: Services, repositories, validators, mappers — mock Firestore via `fake_cloud_firestore`
- **Widget**: Screens and components with pumped `ProviderScope` overrides
- **Golden**: Critical UI (home tiles, profile cards) via `golden_toolkit`
- **Integration**: Full sign-in → action flows against the Firebase Emulator Suite
- Target: **>80%** for `core/`, **>60%** overall

### Organization
```
test/
├── core/services/        # fake_cloud_firestore unit tests
├── core/repositories/
├── features/             # Mirrors lib/features/
└── helpers/              # Fixtures, pump helpers

integration_test/
└── flows/                # End-to-end user journeys
```

### Mocking Firestore
```dart
final fakeFirestore = FakeFirebaseFirestore();
await fakeFirestore.collection('persons').doc('user123').set({...});
final repo = PersonRepository(firestore: fakeFirestore);
```

Tests requiring real Firebase services run against the emulator and are tagged:
```bash
fvm flutter test --tags emulator
```
