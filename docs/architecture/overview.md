# Architecture overview

## Purpose

The human-facing system map for OMW: how the Flutter client is layered, which
Firebase surfaces it talks to, and the rules that hold it together. Read this to
build a mental model before diving into code. The always-loaded agent
conventions (file-size limits, naming, error model) live in the repo-root
`CLAUDE.md`; the canonical data model lives in
`.claude/schema/omw-v10-schema.json` — both are the authority for their domains
and are not duplicated here.

OMW (On My Way) is a cross-platform mobile app for tracking civic and social
impact — people, organizations, programs, asks, fundraising campaigns, and
SDG-aligned actions — with country-hub discovery, verification, reviews, points,
and feed/directory/leaderboard surfaces.

---

## The stack

- **Client**: Flutter 3.41.6 / Dart — a single codebase for iOS and Android.
- **State**: Riverpod with code generation (`@riverpod`).
- **Routing**: `go_router` with typed routes declared in `lib/app/router.dart`.
- **Local storage**: Hive / `shared_preferences` (cache + offline queue).
- **Maps**: `google_maps_flutter` + Places SDK.
- **Backend**: Firebase end-to-end — Auth, Cloud Firestore, Cloud Functions
  (TypeScript), Cloud Storage, Cloud Messaging (FCM), Remote Config, App Check,
  Crashlytics, Analytics.

---

## Client layering

```
lib/
├── main.dart            Entry point — Firebase init, ProviderScope
├── app/                 MaterialApp, theme, router, localization
├── core/                Shared business logic (the brains)
│   ├── services/        Firestore/Auth/Storage wrappers — single source of truth
│   ├── models/          Freezed data classes mirroring the schema
│   ├── repositories/    Data access over services
│   └── utils/
├── features/            Feature-first UI: auth, people, organizations, programs,
│                        asks, actions, fundraising, country_hub, notifications,
│                        moderation, reviews, map, network …
└── widgets/             Shared presentation components
```

Data flows **top-down for reads, bottom-up for writes**:

```
Widget (features/)  ─reads via─►  Riverpod provider  ─►  Repository  ─►  Service  ─►  Firestore/Auth
        ▲                                                                                   │
        └──────────────  AsyncValue (data / loading / error)  ◄───────────────────────────┘
```

Key rules (enforced by `CLAUDE.md`, summarized here):

- **Business logic lives in `core/services/` and `core/repositories/`.** Feature
  widgets are thin presentation layers.
- **Errors propagate as library exceptions inside `core/`** and are converted to
  `AsyncValue.error` at the provider boundary. `sealed class` domain errors
  (e.g. `AuthFailure`) are used only where the UI must pattern-match an outcome,
  not as a universal wrapper.
- **Models are `freezed` + `json_serializable`** — never hand-written
  `fromJson`/`toJson`. Every model traces back to
  `.claude/schema/omw-v10-schema.json`, the single source of truth for entities,
  fields, and relationships.

---

## Backend surfaces

| Surface | Role in OMW |
|---|---|
| **Auth** | User identity (email/password, Google, Apple, anonymous). `Person.id` == Firebase Auth `uid`; every entity references users by uid. Provider on/off state is project-level — see [../operations/firebase-auth-providers.md](../operations/firebase-auth-providers.md). |
| **Firestore** | Primary datastore. Region `nam5` (immutable). Read/write security separation (below). |
| **Cloud Functions** | Server-side callables, triggers, scheduled jobs (TypeScript), in `us-central1`. One function per file under `functions/src/{triggers,callable,scheduled}/`. |
| **Storage** | User/media assets (`us` multi-region to pair with Firestore). |
| **FCM** | Push notifications. |
| **App Check** | Attestation gate in front of Firestore + Identity Toolkit. Operationally subtle — see [../operations/app-check.md](../operations/app-check.md). |
| **Crashlytics / Analytics** | Crash + event telemetry. |

See [firebase-project.md](firebase-project.md) for the concrete `omw-ec087`
identifiers and the region-immutability rule.

---

## Firestore read/write security model

Query scoping follows a strict read/write separation, mirrored in
`firestore/firestore.rules`:

- **Public-discovery reads** (people, organizations, programs, asks, campaigns)
  filter by `visibility` / `status` / geospatial predicates and are gated by
  rules like `allow read: if resource.data.visibility == 'public'`.
- **Private reads** (drafts, notifications, owned-admin lists) and **all writes**
  must filter by `request.auth.uid == resource.data.ownerUid`.
- Security rules are the last line of defence, not the first — never skip the
  auth check on writes.
- Composite queries require an index in `firestore.indexes.json`, deployed
  before the query ships.

---

## Engineering deep-dives

For area-specific patterns, read the relevant file under `.claude/reference/`:
Flutter best-practices, Riverpod state-management, Firebase auth flows, Firestore
data-modeling, security rules, Cloud Functions patterns, FCM, and offline-first
patterns. The current product arc (v12 — navigation, maps, action-completion) is
indexed at `.claude/reference/v12/README.md`.
