# CivicLedger – Software Requirements Specification (SRS)

| | |
|---|---|
| **Project** | CivicLedger – Secure Digital Tax & Municipal Service Platform |
| **Programme** | VTU Community Project (Project Based Learning), Course 1BCP308, AY 2026–27 |
| **Institution** | Government S K S J Technological Institute, Bengaluru – Dept. of Electronics & Communication Engineering |
| **Document version** | 0.1 (Phase 1 draft) |
| **Date** | 2026-12-14 |
| **Status** | DRAFT – derived from the development master prompt only |

> **Source-document notice.** The project synopsis (the primary requirements document) was **not available** in the development environment when this SRS was written. Requirements below come from the master development prompt. Every item whose detail should be confirmed against the synopsis is tagged **[SYN?]** and collected in §10. This SRS must be re-baselined once the synopsis is supplied.

> **Prototype notice.** CivicLedger is an academic prototype. It is **not** an official BBMP or municipal tax calculator. All UAV rates and tax rates shipped with it are *prototype* values and are labelled as such in the UI, receipts and reports.

## 1. Introduction

### 1.1 Purpose
Specify the functional and non-functional requirements of CivicLedger so that design, implementation, testing and the VTU report can be traced to them.

### 1.2 Scope
A digital property-tax management platform that (i) removes manual tax calculation, (ii) makes collections transparent, (iii) lets field collectors work in poor-connectivity areas, and (iv) issues receipts that anyone can verify, even offline, using public-key signatures.

### 1.3 Definitions
| Term | Meaning |
|---|---|
| UAV | Unit Area Value – per-area base rate used in the tax formula |
| Plinth area | Built-up floor area of the property (sq.m) |
| F_struct / F_use | Construction-type and usage factors |
| R_tax | Statutory tax rate applied to the depreciated value |
| PWA | Progressive Web App |
| Idempotency key | Client-generated UUID that makes a payment submission safe to retry |
| Provisional receipt | Receipt signed by a collector device while offline |
| Final receipt | Receipt countersigned by the server after successful synchronisation |

## 2. Overall description

### 2.1 Users
| Actor | Needs |
|---|---|
| Citizen | See own properties, itemised tax, pay (simulated), download and verify receipts |
| Field collector | Work a ward offline, compute tax locally, take collections, issue signed QR receipts, sync later |
| Municipal administrator | Manage people, wards, properties, rates; monitor revenue; reconcile; audit |
| Receipt verifier (anyone) | Scan a QR and check authenticity without trusting the presenter |

### 2.2 Constraints
- Stack fixed by brief: React + Vite + TypeScript + Tailwind (PWA); Node.js + Express + TypeScript; PostgreSQL; Redis where justified; IndexedDB + Service Worker.
- Payments are **simulated**; no real money movement and no payment-gateway credentials.
- Private signing keys must never reach citizen devices; HMAC must not be the public verification mechanism.
- Docker daemon is not available in the Phase 1 build sandbox, so container definitions can be written but not run there **[ENV]**.

### 2.3 Assumptions (to confirm) 
1. One tax assessment per property per financial year; one full payment settles it (no instalments in the prototype). **[SYN?]**
2. "Age in years" is whole completed years between year built and the assessment date. **[SYN?]**
3. Amounts are INR, held as `NUMERIC(14,2)`; rounding is applied once, on the final tax payable (half-up). **[SYN?]**

## 3. Tax calculation requirements (normative)

| ID | Requirement |
|---|---|
| TX-1 | `Gross Base Value = Plinth Area × UAV × F_struct × F_use` |
| TX-2 | `Depreciation = min(0.60, Age × 0.015) × Gross Base Value` |
| TX-3 | `Tax Payable = (Gross Base Value − Depreciation) × R_tax` |
| TX-4 | Prototype factors – construction: RCC 1.0, Tiled/Semi-Pucca 0.7, Temporary 0.5; usage: Residential 1.0, Industrial 1.5, Commercial 2.0 |
| TX-5 | UAV, R_tax, factors, depreciation rate (0.015) and cap (0.60) are stored as configuration, not constants |
| TX-6 | Each config value carries `is_official` and `source_reference`; the UI and receipts flag assessments that used prototype values |
| TX-7 | The same engine (shared TypeScript package) runs on the server and, offline, on the collector device |
| TX-8 | Every assessment stores its input snapshot and the config rows used, so it can be re-explained later |
| TX-9 | Invalid input (area ≤ 0, negative age, unknown type) is rejected, never silently coerced |

## 4. Functional requirements

Priority: **M** must, **S** should. Status column is maintained in `project-logbook/master-progress.md`.

### 4.1 Common / security
| ID | Requirement | Pri |
|---|---|---|
| SEC-1 | Registration/login with JWT access tokens and rotating refresh tokens | M |
| SEC-2 | Passwords hashed with Argon2id | M |
| SEC-3 | RBAC with roles CITIZEN, COLLECTOR, ADMIN enforced server-side on every route | M |
| SEC-4 | Login throttling and temporary lock after repeated failures | S |
| SEC-5 | Append-only, hash-chained audit log for security- and finance-relevant events | M |
| SEC-6 | TLS in deployed environments (reverse proxy in the Compose deployment) | M |

### 4.2 Citizen portal
| ID | Requirement | Pri |
|---|---|---|
| CIT-1 | Register, log in, manage profile | M |
| CIT-2 | Dashboard: properties, dues, recent payments | M |
| CIT-3 | Property detail with assessment and itemised calculation steps | M |
| CIT-4 | Simulated UPI and NetBanking payment, idempotent | M |
| CIT-5 | Payment history | M |
| CIT-6 | Download receipt (PDF) with QR | M |
| CIT-7 | Verify a receipt by QR scan or upload | M |

### 4.3 Collector portal (PWA)
| ID | Requirement | Pri |
|---|---|---|
| COL-1 | Collector login; sees only assigned wards | M |
| COL-2 | Search/look up properties by code, owner or address | M |
| COL-3 | Download and cache ward property data in IndexedDB; usable with no network | M |
| COL-4 | Local tax calculation using cached rate configuration | M |
| COL-5 | Record a collection offline with a client-generated idempotency key | M |
| COL-6 | Issue a QR receipt signed on-device with the device's Ed25519 key | M |
| COL-7 | Pending-transaction queue persisted locally | M |
| COL-8 | Automatic and manual sync; visible per-item status (pending / synced / duplicate / conflict / rejected) | M |
| COL-9 | Installable, works as PWA; Background Sync where the browser supports it, with a foreground fallback | M |

### 4.4 Administrator dashboard
| ID | Requirement | Pri |
|---|---|---|
| ADM-1 | Manage citizens and collectors (create, deactivate, assign wards) | M |
| ADM-2 | Manage wards and properties | M |
| ADM-3 | Configure UAV and tax rates, with effective dates and official/prototype flag | M |
| ADM-4 | Assessment monitoring (generate, re-assess, supersede) | M |
| ADM-5 | Ward-wise revenue analytics with charts | M |
| ADM-6 | Payment reconciliation and sync-conflict resolution (never auto-overwrite) | M |
| ADM-7 | Transaction management and search | M |
| ADM-8 | Audit-log explorer with chain verification | M |
| ADM-9 | Reports and CSV export | M |

### 4.5 Receipts and verification
| ID | Requirement | Pri |
|---|---|---|
| RCP-1 | Receipt payload is canonical JSON, signed with Ed25519 | M |
| RCP-2 | QR carries payload + signature + key id | M |
| RCP-3 | Verification uses only public keys; works offline with a cached key list | M |
| RCP-4 | Device private keys are generated on the collector device and never exported; the server private key never leaves the server | M |
| RCP-5 | After sync the server issues a SERVER_FINAL receipt; the DEVICE_PROVISIONAL receipt remains valid evidence | M |
| RCP-6 | Revoked keys are reported as revoked by verifiers that have an up-to-date key list | M |

### 4.6 Synchronisation and integrity
| ID | Requirement | Pri |
|---|---|---|
| SYN-1 | Every offline transaction has a UUID idempotency key; replays return the original outcome and create nothing new | M |
| SYN-2 | The database allows at most one COMPLETED payment per assessment | M |
| SYN-3 | Conflicts (already paid, amount mismatch, stale assessment, bad signature) are stored with the original payload and flagged, not overwritten | M |
| SYN-4 | Server clock is authoritative; device clock is informational only | M |
| SYN-5 | Sync batches are processed per item, so one bad item does not block the rest | M |

## 5. Non-functional requirements
| ID | Requirement |
|---|---|
| NFR-1 Security | OWASP ASVS-style review in Phase 10: input validation, parameterised SQL, rate limiting, secure headers, CORS allow-list, no secrets in repo |
| NFR-2 Usability | Responsive (mobile, tablet, desktop); WCAG 2.1 AA as target; keyboard navigable forms; empty/loading/error states; confirmation for sensitive actions |
| NFR-3 Reliability | Financial writes in DB transactions; sync is safe to retry |
| NFR-4 Performance | Property search over a cached ward (≈ thousands of records) returns without perceptible delay on a mid-range phone **[target to be measured, not yet verified]** |
| NFR-5 Maintainability | Modular TypeScript, shared types/engine package, lint + format + tests in CI |
| NFR-6 Portability | `docker compose up` brings up db, cache, api, web **[cannot be run in Phase 1 sandbox]** |
| NFR-7 Honesty | Prototype vs official rates always labelled; no feature claimed without a passing test |

## 6. Data requirements
See `database-design.md`. Entities: users, roles, wards, properties, collectors, collector_wards, collector_devices, tax_rate_configs, tax_assessments, transactions, digital_receipts, signing_keys, sync_records, audit_logs, refresh_tokens.

## 7. External interfaces
- REST/JSON over HTTPS (`/api/v1/...`), OpenAPI description produced in Phase 2–3.
- Browser APIs: IndexedDB, Service Worker, Background Sync (optional), Web Crypto (Ed25519 where supported, library fallback), camera for QR scanning.
- Simulated payment provider: internal module, no external calls.

## 8. Out of scope (stated up front)
Real payment gateways; real BBMP data or rates; instalment/penalty/rebate rules not described in the brief; native mobile apps (PWA only); SMS/e-mail delivery.

## 9. Traceability
Each requirement ID is referenced from test cases in `testing-record.md` as tests are written. At Phase 1 **no requirement is implemented**; the only verified artefact is the database schema (see testing record).

## 10. Open items to resolve against the synopsis
1. Exact wording/scope of the objectives and the list of modules in the synopsis.
2. Whether penalties, rebates or arrears are expected.
3. Definition of "Age in Years" (whole years vs fractional) and rounding rule.
4. Official ward list/size to seed (BBMP has many wards; prototype will seed a small subset).
5. Team members, guide name and evaluation criteria for the report front-matter.
6. Survey/interview work described in the synopsis, if any (no results exist yet and none will be invented).
7. Any technology deviations from the stack listed in the master prompt.
