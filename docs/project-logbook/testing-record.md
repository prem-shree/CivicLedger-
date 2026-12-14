# Testing Record

Only tests that were actually executed are listed, with their real results.

## TR-001 – Database schema integrity (2026-12-14)

- **Target:** `database/schema.sql`, PostgreSQL 16.15 (Ubuntu), fresh cluster, `initdb` defaults.
- **Method:** Create database → load schema with `ON_ERROR_STOP=1` → run `database/tests/schema_integrity.sql`.
- **Setup result:** schema loaded without error; 15 tables created in `public`.
- **Requirements covered:** SYN-1, SYN-2, SEC-5, TX-6 (DB part), data-integrity assumptions.

| ID | Check | Result |
|---|---|---|
| T1 | First completed payment accepted | PASS |
| T2 | Duplicate idempotency key rejected | PASS |
| T3 | Second COMPLETED payment for same assessment rejected | PASS |
| T4 | FAILED attempt recorded next to a COMPLETED payment | PASS |
| T5 | Payer and collector both set rejected | PASS |
| T6 | Zero amount rejected | PASS |
| T7 | Case-insensitive duplicate e-mail rejected | PASS |
| T8 | Zero plinth area rejected | PASS |
| T9 | Official rate without source_reference rejected | PASS |
| T10 | Second active config for same parameter rejected | PASS |
| T11 | Second CURRENT assessment for property+FY rejected | PASS |
| T12 | Audit hash chain links consecutive rows | PASS |
| T13 | Audit UPDATE blocked | PASS |
| T14 | Audit DELETE blocked | PASS |
| T15 | Audit TRUNCATE blocked | PASS |
| T16 | Non-32-byte Ed25519 public key rejected | PASS |

**Totals: 16 PASS, 0 FAIL.** The first attempt to run this test crashed the PostgreSQL server for an environment reason (ISS-002), not a test failure; the table above is from the clean re-run.

**Not covered:** concurrent insert races, application-level behaviour, superuser bypass, performance.

## Pending test types
Unit (tax engine), API integration, offline/sync scenarios, receipt signature verification, UI/accessibility, security review.
