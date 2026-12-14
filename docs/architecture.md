# CivicLedger – System Architecture

Status: **design (Phase 1)**. Nothing in this document is implemented yet, except the database schema in `database/schema.sql`.

## 1. Context

```mermaid
flowchart LR
  C[Citizen<br/>browser / PWA] -->|HTTPS REST| API
  F[Field collector<br/>PWA + IndexedDB] -->|HTTPS REST, batch sync| API
  A[Administrator<br/>browser] -->|HTTPS REST| API
  V[Anyone verifying a receipt<br/>scans QR] -.->|offline, public keys only| F
  API[Express API<br/>Node.js + TypeScript] --> PG[(PostgreSQL)]
  API --> R[(Redis<br/>rate limit, token deny-list, cache)]
```

## 2. Monorepo layout

```
apps/web        React + Vite + TS + Tailwind PWA (citizen, collector, admin route groups)
apps/api        Express + TS REST API
packages/shared tax engine, receipt canonicalisation + Ed25519 verify, DTO types, zod schemas
database/       schema.sql → ordered migrations (Phase 2), seed, integrity tests
infra/          Dockerfiles, docker-compose, reverse proxy config
docs/           SRS, architecture, DB design, logbook, reports
```

**Decision: one shared package.** The tax engine and receipt verification must behave identically on the server and on an offline device. Putting them in `packages/shared` guarantees one implementation and one test suite.

## 3. Components

| Component | Responsibility |
|---|---|
| Auth module | Argon2id hashing, JWT access (short-lived) + rotating refresh tokens, lockout, RBAC middleware |
| Master-data module | Wards, properties, citizens, collectors, assignments |
| Rates module | Versioned `tax_rate_configs`, prototype/official flag |
| Assessment module | Runs shared engine, stores snapshot, supersedes old rows |
| Payment module | Simulated UPI/NetBanking, idempotent, one COMPLETED per assessment |
| Receipt module | Canonical JSON, Ed25519 server signing, PDF + QR generation |
| Sync module | Batch ingest, per-item idempotency, conflict detection, server countersign |
| Audit module | Writes to hash-chained `audit_logs` in the same DB transaction as the action |
| Reporting module | Aggregates by ward/period, CSV export |

Redis is used only where justified: login/API rate limiting, refresh-token deny-list, and short-lived caching of dashboard aggregates. The system must remain correct if Redis is flushed (PostgreSQL is the source of truth).

## 4. Offline architecture (collector PWA)

```mermaid
sequenceDiagram
  participant UI as Collector UI
  participant IDB as IndexedDB
  participant SW as Service Worker
  participant API as API
  Note over UI,API: Online – prepare
  UI->>API: login, GET ward data + rate config + key list
  API-->>IDB: properties, rates, trusted public keys
  Note over UI,IDB: Offline – collect
  UI->>IDB: search property, compute tax (shared engine)
  UI->>UI: sign receipt payload with device Ed25519 key
  UI->>IDB: store pending txn (idempotency key) + provisional receipt
  Note over SW,API: Online again – sync
  SW->>API: POST /sync/batch (items with idempotency keys)
  API->>API: verify signature, check duplicate / already paid / amount / stale
  API-->>IDB: per-item result + SERVER_FINAL receipt
```

- **Stores:** `properties`, `rates`, `trustedKeys`, `pendingTxns`, `receipts`, `meta`.
- **Sync trigger:** Background Sync where supported; otherwise `online` event, app start and a manual button.
- **Per-item results:** `ACCEPTED`, `DUPLICATE` (same key, returns original), `CONFLICT`, `REJECTED`. Conflicts stay in the device queue marked as such and appear in the admin reconciliation view. Nothing is overwritten.

## 5. Receipt signing and verification

Problem: a signed receipt must be creatable offline but verifiable by anyone, without giving signing power to citizens.

**Design.**
1. Each collector device generates its own Ed25519 key pair on first use. The private key stays on that device (non-extractable WebCrypto key where the browser supports Ed25519, otherwise a vetted JS implementation with the key held in IndexedDB – weaker, recorded as a known limitation). The public key is registered to the server under the collector's account and stored in `signing_keys`.
2. The server has its own Ed25519 key; the private key is supplied by environment/secret store and is never in the DB or the web bundle.
3. QR content: `{ v, kid, payload, sig }` where `payload` is canonical JSON (sorted keys, no whitespace, UTF-8) containing receipt number, property code, assessment id, amount, financial year, collector id, device id, issued-at, prototype-rates flag and idempotency key.
4. Verifiers hold a **trusted key list** (server public key plus active collector-device keys), itself signed by the server key and cached on devices and in the citizen app. Verification = lookup `kid`, check key not revoked in the cached list, verify Ed25519 over the exact payload bytes.
5. After sync the server issues a `SERVER_FINAL` receipt signed by the server key; the provisional receipt remains valid proof of collection.

**Residual risks (documented, not hidden):** a stolen unlocked collector device can sign until its key is revoked; offline verifiers only learn of revocations when their key list was last refreshed; device clock is untrusted, so issue time is checked against server time at sync.

HMAC is **not** used for receipts, because verifying it needs the secret, which would then have to be shipped to every verifier.

## 6. Synchronisation conflict rules

| Situation | Outcome |
|---|---|
| Idempotency key already processed | `DUPLICATE`, original result returned, no new row |
| Assessment already has a COMPLETED payment from a different key | `CONFLICT: ALREADY_PAID`, payload kept in `sync_records` for admin review |
| Amount differs from the assessment's `tax_payable` | `CONFLICT: AMOUNT_MISMATCH` |
| Assessment superseded since the device cached it | `CONFLICT: STALE_ASSESSMENT` |
| Signature invalid / key unknown or revoked | `REJECTED`/`CONFLICT: BAD_SIGNATURE` |
| Property not in collector's assigned wards | `REJECTED` |

The database enforces the last line of defence: unique `idempotency_key` and a partial unique index allowing one COMPLETED transaction per assessment.

## 7. Security architecture

- Argon2id (memory-hard) for passwords; opaque refresh tokens stored only as SHA-256 hashes.
- JWT access tokens carry `sub` and `role`; role is re-checked against the DB for sensitive admin actions.
- Zod validation on every request body; parameterised SQL only.
- Helmet headers, CORS allow-list, rate limiting (Redis-backed in deployment).
- Audit log: hash-chained, UPDATE/DELETE/TRUNCATE blocked by trigger. A database superuser can still bypass triggers; the chain makes tampering *detectable* by the verify-chain admin tool, not impossible.
- TLS terminated at the reverse proxy in the Compose deployment; the local dev setup uses plain HTTP.

## 8. Deployment (planned)

`docker compose`: `db` (postgres:16), `cache` (redis:7), `api`, `web` (static build behind nginx/Caddy with TLS). **Not runnable in the Phase 1 sandbox** (no Docker daemon); validation of this section is deferred to Phase 10 on a machine with Docker.

## 9. Architecture decisions

See `project-logbook/technical-decisions.md` (TD-001 … TD-008).
