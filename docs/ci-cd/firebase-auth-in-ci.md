# Firebase authentication & deploy gotchas in CI

## Purpose

Two non-obvious failure modes that will cost you a debugging cycle each if you
don't know them up front: how the CI pipeline authenticates to Firebase (and the
one credential that silently breaks two jobs at once), and where the Cloud
Functions Node runtime is *actually* configured. Read before your first
`functions-deploy` or emulator-based `integration` run.

---

## The `FIREBASE_TOKEN` trap — one stale token breaks two jobs

**Root cause to remember:** the pipeline authenticates Firebase with the
**`FIREBASE_TOKEN`** CI/CD variable (a `firebase login:ci` token). It is defined
project-wide (unscoped), so it is present in **every** job's environment, and
`firebase-tools` **auto-detects `FIREBASE_TOKEN` and prefers it** over the
on-disk interactive login (`~/.config/configstore/firebase-tools.json`) and over
Application Default Credentials.

When that token is expired or revoked, **both** Firebase-touching jobs fail with
`Authentication Error: Your credentials are no longer valid`:

- **`functions-deploy`** (Linux runner): `firebase-tools deploy --only
  functions,firestore:rules,firestore:indexes --token "$FIREBASE_TOKEN"
  --project omw-ec087` → deploy auth fails.
- **`integration`** (macOS runner): `firebase emulators:exec` picks up
  `FIREBASE_TOKEN` from the environment (the trace literally prints
  "Authenticating with FIREBASE_TOKEN is deprecated"); the Functions Emulator
  then cannot read Google Cloud **Secret Manager**, so the one secret-dependent
  flow test errors while the rest pass.

**The trap** (it has caused a wrong diagnosis before): running
`firebase login --reauth` on the runner does **not** fix this. `FIREBASE_TOKEN`
shadows the interactive login — `firebase-tools` never reads configstore while
the env var is set.

**The fix (one action fixes both jobs):** regenerate the token with
`firebase login:ci` and paste it into the `FIREBASE_TOKEN` CI/CD variable
(in the CI settings UI, not anywhere it would be logged). Then retry both jobs.

**Durable fix:** migrate to a service-account key via
`GOOGLE_APPLICATION_CREDENTIALS`. `firebase-tools` recommends this and `--token`
is deprecated and slated for removal.

**Dependency note:** `functions-deploy` declares `needs: [check,
check-functions]` only — **not** `integration`. So a green `check` un-gates the
production deploy regardless of whether `integration` passed. Keep that in mind
when reasoning about what protects production.

> Observed once on a push to `main`: both `integration` and `functions-deploy`
> failed on the same stale `FIREBASE_TOKEN`; a runner re-auth was shadowed and
> had no effect.

---

## Deploy gotcha — the Cloud Functions runtime lives in `firebase.json`, not `package.json`

`firebase.json` declares an explicit `"runtime": "nodejsXX"` inside the
`functions[]` array. **This field takes precedence over
`functions/package.json` `engines.node`** when `firebase-tools` computes the
deploy target runtime.

Bumping only `engines.node` produces a deploy that reports "Successful update
operation" for every function but **keeps the old runtime** — the CLI debug log
shows the PATCH body's `buildConfig.runtime` reading from `firebase.json`, not
`package.json`. This was discovered during a Node 20 → 22 migration: the first
two deploys after bumping `engines.node` vacuously "succeeded" with every
function still on the old runtime.

**How to apply:** when migrating the Cloud Functions runtime (e.g. Node 22 → 24),
edit **both** `firebase.json` `functions[].runtime` **and**
`functions/package.json` `engines.node`, and keep them in sync. A mismatch is
silent — `firebase-tools` does not warn.

**Secondary pitfall:** `firebase-tools` has a source-hash skip optimization that
skips updates when no `.ts` content changed. Config-only changes
(`firebase.json` / `package.json`) don't invalidate that hash, so a config-only
redeploy can be skipped. If you change only config, also touch any source file
(trivial whitespace is fine) to force the planner past the skip gate. The
symptom of hitting it is "Successful update operation" messages with no actual
runtime change in `functions:list`.
