# The `omw-ec087` Firebase project

## Purpose

The reference card for OMW's single Firebase project. Read this before
provisioning anything region-sensitive (Cloud Functions, Storage), before
debugging auth/App Check, or when you need a project identifier. These are
stable facts; rotating secret *values* live in the team vault, not here.

---

## Identity

| Fact | Value | Notes |
|---|---|---|
| Project id | `omw-ec087` | Used everywhere, including the emulator (`--project omw-ec087`). |
| Project number | `508192487940` | |
| iOS App ID | `1:508192487940:ios:4fdad85b910f6e1cc15351` | |
| Bundle id | `org.omw.omw` | Committed in `ios/Runner.xcodeproj/project.pbxproj`. |
| Apple Team ID | `3D6KH36DB5` | Committed in the pbxproj. |
| Production domain | `theglobalcall.org` (app at `app.theglobalcall.org`) | See [../operations/dns-and-hosting.md](../operations/dns-and-hosting.md). |

These identifiers are embedded in the shipped binary and committed config, so
they are documented here. Private keys, service-account JSON, tokens, and the
like are **never** in the repo — get them from the team secret vault.

---

## Firestore region — `nam5` (and it is immutable)

Firestore is provisioned in the **`nam5`** multi-region (United States), chosen
because the initial target market is the US, to minimise read/write latency for
the primary user base.

**Firestore regions are immutable.** This decision cannot be changed without
creating a new Firebase project and migrating data. Consequences:

- **Pin Cloud Functions to a US region.** `us-central1` is the conventional pair
  for `nam5` — keeps function ↔ Firestore latency low. Do not default to
  `europe-west1` out of habit. (All deployed functions are in `us-central1`.)
- **Pin Cloud Storage buckets to the `us` multi-region** to pair with Firestore.
- **Expect a ~150 ms round-trip floor for users far from the US** (e.g. EU users
  on a map screen). Plan UI feedback accordingly — skeletons, optimistic writes.
- **Do not propose "just change the Firestore region" — it is not an option.**
  If EU/APAC latency ever becomes a real complaint, the remediation is a second
  Firebase project in another region sharded by user location (a large
  refactor), not a region change.

---

## Auth

Firebase Auth owns identity: email/password, Google, Apple, and anonymous.
`Person.id` maps to the Auth `uid`. **Which providers are enabled is
project-level state, not shipped with the app** — a correct client call can
still fail with `operation-not-allowed` if the provider is disabled on the
project. The procedure to inspect and flip providers is in
[../operations/firebase-auth-providers.md](../operations/firebase-auth-providers.md).

---

## App Check

App Check attests app integrity in front of Firestore and Identity Toolkit. The
iOS path depends on a `com.apple.developer.devicecheck.appattest-environment`
entitlement being baked into the signed binary (not merely enabled on the App
ID). This was the root cause of a chronic 100%-INVALID incident; the full
evidence chain, verification one-liner, and REST playbooks are in
[../operations/app-check.md](../operations/app-check.md).
