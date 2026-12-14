# CivicLedger – Database Design

Status: **schema designed and loaded on PostgreSQL 16.15; 16 integrity checks passed** (`database/schema.sql`, `database/tests/schema_integrity.sql`; results in `project-logbook/testing-record.md`). Not yet wired to any application code.

## 1. Conventions
UUID primary keys (`gen_random_uuid()`), `TIMESTAMPTZ` for all times, `NUMERIC(14,2)` for INR amounts, enums for closed vocabularies, foreign keys everywhere, check constraints for domain rules, indexes on every foreign key used in lookups.

## 2. Entity-relationship diagram

```mermaid
erDiagram
  roles ||--o{ users : has
  users ||--o| collectors : "is a"
  users ||--o{ properties : owns
  users ||--o{ refresh_tokens : holds
  wards ||--o{ properties : contains
  collectors ||--o{ collector_wards : assigned
  wards ||--o{ collector_wards : covers
  collectors ||--o{ collector_devices : registers
  collector_devices ||--o| signing_keys : "has public key"
  properties ||--o{ tax_assessments : assessed
  tax_rate_configs }o--o{ tax_assessments : "snapshotted in"
  tax_assessments ||--o{ transactions : "paid by"
  transactions ||--o{ digital_receipts : evidenced
  signing_keys ||--o{ digital_receipts : signs
  collectors ||--o{ sync_records : submits
  collector_devices ||--o{ sync_records : from
  sync_records }o--o| transactions : "resulted in"
  users ||--o{ tax_rate_configs : created
```

`audit_logs` is deliberately not linked by foreign keys so it outlives any referenced row.

## 3. Tables

| Table | Purpose | Key constraints |
|---|---|---|
| roles | CITIZEN / COLLECTOR / ADMIN | code check |
| users | All accounts; Argon2id hash | unique `lower(email)` |
| refresh_tokens | Rotating refresh tokens (hash only) | unique token_hash |
| wards | Municipal wards | unique ward_no |
| collectors | Collector profile for a user | unique user_id, employee_code |
| collector_wards | Collector ↔ ward assignment | PK (collector, ward) |
| properties | Property register | plinth_area > 0, unique property_code |
| tax_rate_configs | UAV, factors, R_tax, depreciation parameters | one active row per (FY, type, key, ward); `is_official` requires `source_reference` |
| tax_assessments | Snapshot of inputs, outputs and config ids | one CURRENT per (property, FY) |
| collector_devices | Registered devices | revocable |
| signing_keys | **Public** Ed25519 keys only | 32-byte key; device keys must reference a device |
| transactions | Payments (citizen or field) | unique idempotency_key; **one COMPLETED per assessment**; exactly one of payer/collector |
| digital_receipts | Signed receipts | unique receipt_no; 64-byte signature; immutable (trigger) |
| sync_records | Every offline item received, with verbatim payload and outcome | unique idempotency_key |
| audit_logs | Append-only event log | hash chain; UPDATE/DELETE/TRUNCATE blocked |

## 4. Integrity mechanisms
1. **No duplicate payment on retry:** `transactions.idempotency_key` UNIQUE; `sync_records.idempotency_key` UNIQUE.
2. **No double settlement:** partial unique index `transactions(assessment_id) WHERE status='COMPLETED'`. Failed attempts may coexist.
3. **No silent overwrite:** conflicting offline items are kept in `sync_records` with `status='CONFLICT'`, a typed reason and the original JSON payload; resolution fields record who resolved and why.
4. **Append-only audit:** insert trigger computes `row_hash = SHA-256(prev_hash | fields)` under an advisory lock; mutation triggers raise an exception.
5. **Reproducible assessments:** inputs, outputs and `rate_config_ids` are copied into `tax_assessments`.
6. **Prototype labelling:** `tax_rate_configs.is_official` defaults to FALSE; assessments carry `uses_prototype_rates`.

## 5. Verified behaviour (Phase 1)
Checks T1–T16 in `database/tests/schema_integrity.sql` exercise: first payment accepted, duplicate idempotency key rejected, second COMPLETED payment rejected, failed attempt allowed, payer+collector ambiguity rejected, zero amount rejected, case-insensitive duplicate e-mail rejected, zero plinth area rejected, official rate without source rejected, duplicate active rate rejected, second CURRENT assessment rejected, audit chain linking, audit UPDATE/DELETE/TRUNCATE blocked, short public key rejected. Actual outcome: 16 PASS, 0 FAIL on PostgreSQL 16.15.

## 6. Known limitations / to revisit
- Triggers do not stop a PostgreSQL superuser; production deployment should use a least-privilege application role without `ALTER`/`DISABLE TRIGGER` rights (Phase 10).
- Partial payments/instalments are not modelled (assumption in SRS §2.3).
- `digital_receipts` immutability covers UPDATE/DELETE but not TRUNCATE; add before release.
- `sync_records` CHECK on status/conflict is simple and will be tightened when the sync service is written.
- Schema is a single file; Phase 2 splits it into ordered migrations with a migration runner.
