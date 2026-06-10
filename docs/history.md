# Project history & plan archive

## Purpose

A map over the project's evolution and the plan archive in `.agents/plans/`. Read
this to understand how OMW reached its current shape and to find the canonical
plan behind any phase. Each phase's plan file holds the detailed task breakdown;
this page is the index, not a copy.

> The plan archive in `.agents/plans/` also contains many **feature-level** plans
> (network, directory, search-bar unification, city selector, org management,
> connections, …) that landed between or within phases. They follow the same
> `kebab-case-name.md` convention; browse the directory for the full set.

---

## Phase lineage

| Phase | Canonical plan(s) in `.agents/plans/` | Outcome |
|---|---|---|
| 1 — Core identity & profile | `phase-1-core-identity-and-profile.md` | Auth + Person profile foundation |
| 2 — Map & discovery | `phase-2-map-and-discovery.md` | Map-first discovery surface |
| 3 — Actions & programs | `phase-3-actions-and-programs.md` | Action + Program entities |
| 4 — Asks & social | `phase-4-asks-and-social.md` | Asks + social graph |
| 5 — Shared component library & shell route | `phase-5-shared-component-library-and-shell-route.md`, `phase-5-5-prototype-retrofit-sweep.md` | Shared widgets + shell navigation; prototype retrofit |
| 6 — Home onboarding & first-run gate | `phase-6-home-onboarding-and-first-run-gate.md` | First-run onboarding flow |
| 7 — Country hub & international days | `phase-7-country-hub-and-international-days.md` | Country hubs + international days |
| 8 — Funders & opportunities | `phase-8-funders-and-opportunities-mock.md` | Funders/opportunities (mock data) |
| 9 — Org onboarding parity | `phase-9-org-onboarding-parity.md` | Organization onboarding |
| 10 — Production readiness & deployment | `phase-10-production-readiness-and-deployment.md`, `phase-10-2-core-infra.md`, `phase-10-3-integration.md`, `phase-10-3-ios-cooperative-deploy.md` | GitLab CI, signing, emulator integration tests, first TestFlight cut |
| 11 — HTML parity | `phase-11-html-parity-4-day-plan.md` + bundle plans `phase-11-bundle-1a … 4c` | UI brought to HTML-prototype parity across all surfaces |
| v12 — Navigation, Maps & Action-Completion | `v12-phase-1-comprehensive.md`, `v12-phase-2-comprehensive.md` | Nav/IA restructure, stronger maps, action-completion + review loop; recommender/communities/derived-stats |

---

## v12 arc — what shipped

The v12 arc reorients the product around the v12 prototype (visual source of
truth: `.claude/prototype/omw_app_v12.html`). Its detailed reference set is
`.claude/reference/v12/README.md`.

- **Phase 1** (heavy lifting): schema/models/rules/indexes, backend
  callables+triggers, nav/IA restructure (bottom-nav slot 4 → "My Impact";
  Discover surface), 6-type create-action flow, country government priorities,
  the action-completion + review loop. Backend deployed to `omw-ec087`.
- **Phase 2** (intelligence + polish): recommender/affinity engine, communities,
  Person→Org follow, derived org/person stats + scheduled aggregation, fundraising
  auto-link, map pin labels. Backend deployed to `omw-ec087`.

---

## Current state

**Releases ship as version tags (`v1.0.0-rc.N`) that trigger the GitLab
`ios-testflight` job.** For the authoritative current release, read the latest
`git tag` and the GitLab pipeline status — do not rely on a number written here,
which would go stale. The ship mechanic and the CI/CD architecture are documented
in [ci-cd/pipeline-architecture.md](ci-cd/pipeline-architecture.md) and
[ci-cd/signing-and-release.md](ci-cd/signing-and-release.md).
