# CivicLedger – Secure Digital Tax & Municipal Service Platform

VTU Community Project (1BCP308, AY 2026–27) – Government S K S J Technological Institute, Bengaluru, Dept. of ECE.

> **Prototype.** Not an official BBMP or municipal tax calculator. Rates shipped with this project are prototype values.

## Status (2026-12-14)
Phase 1 (requirements and setup) in progress. **No application features are implemented yet.** The PostgreSQL schema in `database/` is the only executable artefact and passed 16 integrity checks on PostgreSQL 16.15.

## Layout
`apps/web` · `apps/api` · `packages/shared` · `database/` · `infra/` · `docs/`

## Documentation
- `docs/srs.md` – requirements (draft, synopsis pending)
- `docs/architecture.md` – architecture and offline/receipt design
- `docs/database-design.md` – schema and integrity rules
- `docs/phase-1-plan.md` – plan
- `docs/project-logbook/` – logbook, tests, issues, decisions, reports

## Run the database checks
```bash
createdb civicledger_test
psql -v ON_ERROR_STOP=1 -d civicledger_test -f database/schema.sql
psql -d civicledger_test -f database/tests/schema_integrity.sql   # look for PASS/FAIL notices
```
