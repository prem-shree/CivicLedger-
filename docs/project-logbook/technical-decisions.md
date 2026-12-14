# Technical Decisions

Format: context → decision → consequences. Status is **Proposed** until the implementing phase verifies it.

**TD-000 Environment baseline (2026-12-14).** Node 22, npm 10, PostgreSQL 16 binaries, Redis 7, Docker CLI present; Docker daemon absent. Consequence: Compose files can be authored but not run here; PostgreSQL is tested by starting a local instance directly.

**TD-001 npm workspaces monorepo** (`apps/web`, `apps/api`, `packages/shared`). Shared tax engine and receipt verification are used by server and offline client – one implementation, one test suite. *Proposed.*

**TD-002 Money as NUMERIC(14,2) in DB; integer paise in code.** Avoids binary floating-point error; round half-up once on final tax payable. *Proposed; rounding rule to confirm against synopsis.*

**TD-003 Rates are data, not constants.** `tax_rate_configs` with `is_official` + `source_reference`; assessments snapshot inputs and config ids. Meets "configurable" and "do not claim official" requirements. *Schema verified (TR-001 T9, T10); engine pending.*

**TD-004 Per-device Ed25519 keys + server key + signed trusted-key list.** Offline receipts need a signing key on the collector device; citizens never receive private keys. Verifiers need only public keys. Trade-off: a stolen unlocked device can sign until revoked; offline verifiers see revocations only after refreshing the key list. HMAC rejected (verifier would need the secret). *Proposed.*

**TD-005 Idempotency by client UUID + DB unique constraints.** Application checks are advisory; the unique index on `idempotency_key` and the partial unique index "one COMPLETED per assessment" are authoritative. *Verified at DB level (TR-001 T2, T3).*

**TD-006 Conflicts are stored, never overwritten.** `sync_records` keeps the verbatim payload and a typed conflict reason; admin resolves with a note. *Schema in place; logic pending.*

**TD-007 Hash-chained append-only audit log** enforced by triggers. Detects tampering; does not stop a superuser (documented). *Verified (TR-001 T12–T15).*

**TD-008 Redis only for rate limiting, token deny-list and aggregate caching.** PostgreSQL stays the source of truth; system must work if Redis is emptied. *Proposed.*

**TD-009 Age in years = whole completed years** (assumption pending synopsis). *Open.*
