# Phase 1 Implementation Plan

Goal: finish requirements and project setup so Phase 2 can start on solid ground. Milestones are small and each ends with verification and a logbook update.

| Milestone | Scope | Verification | State |
|---|---|---|---|
| M1.1 | Inspect environment, repo, tools | Recorded in daily log | Done 2026-12-14 |
| M1.2 | SRS, architecture, DB design, directory structure, logbook | Documents exist; schema loads and 16 checks pass | Done 2026-12-14 |
| M1.3 | **Reconcile with synopsis** | Every `[SYN?]` item in SRS §10 closed or changed | Blocked – synopsis needed |
| M1.4 | npm workspaces, TypeScript strict config, ESLint, Prettier, Vitest, root scripts | `npm install`, `npm run lint`, `npm test` succeed on a trivial test | Next |
| M1.5 | CI workflow (GitHub Actions: install, lint, typecheck, test, DB schema check with Postgres service) | Workflow file present; run result recorded only after it actually runs | Pending |
| M1.6 | `.env.example`, Dockerfiles and `docker-compose.yml` authored | Files lint-checked; **not runnable here** (no Docker daemon) | Pending |

## Suggested order after Phase 1
1. Phase 4 core first, as a pure library: tax engine in `packages/shared` with unit tests (no I/O, quick to verify, needed by every portal).
2. Phase 2: migrations runner, Argon2id auth, JWT, RBAC, with integration tests against a real PostgreSQL.
3. Continue in the order given in the master prompt.

## Test strategy summary
- Unit: tax engine edge cases (zero age, age at the 40-year cap, age beyond cap, minimal area, rounding boundaries, invalid input).
- DB: SQL integrity tests (exists).
- API: integration tests with real PostgreSQL.
- Offline/sync: scenario tests (duplicate replay, already paid, amount mismatch, stale assessment, revoked key).
- Crypto: sign/verify round trip, tampered payload, wrong key, revoked key.
- UI: Playwright smoke and accessibility checks (Chromium is available in the sandbox).

## Risks
Synopsis mismatch; Ed25519 WebCrypto support varies across browsers (fallback library needed); Docker not testable in sandbox; Background Sync is not available in all browsers (foreground fallback planned).
