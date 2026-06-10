# OMW Documentation

This is the canonical documentation for OMW (On My Way). It is written for a
developer inheriting the codebase — human or AI agent — who does **not** have
access to the original author's machine.

**New here? Start with [onboarding.md](onboarding.md).** It takes you from a
fresh `git clone` to a running app in about 30 minutes.

> Two companion documents live outside this tree and are the authority for
> their own domains: the repo-root **`CLAUDE.md`** holds the always-loaded
> agent conventions (code style, layering rules), and **`PRD.md`** holds the
> product requirements. This `docs/` tree is the home for onboarding,
> operations, and CI/CD knowledge. Area-specific engineering deep-dives live
> under `.claude/reference/`.

## Map

| Document | When to read |
|---|---|
| [onboarding.md](onboarding.md) | **First.** Clone → run → emulator → test → build, end to end |
| [architecture/overview.md](architecture/overview.md) | Understand the Flutter client layering and the Firebase backend surfaces |
| [architecture/firebase-project.md](architecture/firebase-project.md) | The `omw-ec087` reference card: region (immutable), project identifiers, auth + App Check posture |
| [ci-cd/pipeline-architecture.md](ci-cd/pipeline-architecture.md) | **Setting up CI on your own tool.** Vendor-neutral pipeline contract + GitLab→GitHub Actions→Bitrise→Codemagic portability matrix |
| [ci-cd/signing-and-release.md](ci-cd/signing-and-release.md) | iOS + Android release-signing model and the secret-*name* inventory (values live in the team vault) |
| [ci-cd/firebase-auth-in-ci.md](ci-cd/firebase-auth-in-ci.md) | The `FIREBASE_TOKEN` credential trap and the `firebase.json` runtime-override gotcha |
| [ci-cd/local-release-signing.md](ci-cd/local-release-signing.md) | Running a Release build on a USB iPhone locally (a non-committed workflow patch) |
| [operations/app-check.md](operations/app-check.md) | Firebase App Check: the entitlement root-cause, verification, and REST playbooks |
| [operations/ios-permissions.md](operations/ios-permissions.md) | The iOS TCC purpose-string contract: which plugins force which `Info.plist` keys |
| [operations/firebase-auth-providers.md](operations/firebase-auth-providers.md) | Flipping Firebase Auth sign-in providers on/off via the Identity Toolkit Admin API |
| [operations/observability.md](operations/observability.md) | Reading Cloud Functions logs and App Check / Firestore metrics from the terminal |
| [operations/dns-and-hosting.md](operations/dns-and-hosting.md) | The production domain, DNS editor, Firebase Hosting, and certificates |
| [history.md](history.md) | The phase lineage — a map over the plan archive in `.agents/plans/` |

## Conventions for this tree

- Every document opens with a `## Purpose` line stating what it is and when to
  read it.
- **Architecture and procedures are documented here; secret *values* are not.**
  You will see identifiers that are already embedded in the shipped app or in
  committed config (project id, bundle id, Apple Team ID, region). You will
  **never** see private keys, tokens, passwords, or absolute paths to key
  material — those live in the team secret vault and are referenced by name.
- `scripts/docs_lint.sh` enforces the rules above (no leaked secrets, no dead
  links) and runs as part of validation.
