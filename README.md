# OMW — On My Way

Cross-platform mobile app (iOS + Android) for tracking civic and social impact:
people, organizations, programs, asks, fundraising campaigns, and SDG-aligned
actions. Country-hub discovery with verification, reviews, points/badges, and
feed/directory/leaderboard surfaces.

## New here?

**→ Start with [`docs/onboarding.md`](docs/onboarding.md)** — it takes you from a
fresh clone to a running app (real backend + local emulator), the test suite, and
release builds in about 30 minutes.

The full documentation set lives in [`docs/`](docs/README.md):

- [Architecture overview](docs/architecture/overview.md) and the
  [`omw-ec087` project card](docs/architecture/firebase-project.md)
- [CI/CD pipeline architecture](docs/ci-cd/pipeline-architecture.md) —
  vendor-neutral, with a GitLab → GitHub Actions → Bitrise → Codemagic
  portability matrix
- Operational runbooks: [App Check](docs/operations/app-check.md),
  [iOS permissions](docs/operations/ios-permissions.md),
  [auth providers](docs/operations/firebase-auth-providers.md),
  [observability](docs/operations/observability.md),
  [DNS & hosting](docs/operations/dns-and-hosting.md)
- [Project history](docs/history.md)

## Tech stack

- **Mobile**: Flutter 3.41.6 / Dart (single codebase for iOS + Android), pinned
  via FVM (`.fvmrc`)
- **Backend**: Firebase — Auth, Cloud Firestore, Cloud Functions (TypeScript),
  Storage, FCM, Remote Config, App Check, Crashlytics, Analytics
- **State**: Riverpod (code generation) · **Routing**: go_router · **Maps**:
  google_maps_flutter + Places
- **Local storage**: Hive / shared_preferences
- **CI/CD**: GitLab CI (self-hosted macOS + Linux runners) → TestFlight + Google
  Play Internal Testing

## Conventions & deep-dives

Code conventions (file-size limits, naming, the freezed/Riverpod/error-model
rules), the canonical schema, and area-specific engineering guides are documented
in the repo-root **`CLAUDE.md`** and under **`.claude/reference/`** — those are
the single source of truth and are not duplicated here. Product requirements live
in **`PRD.md`**.
