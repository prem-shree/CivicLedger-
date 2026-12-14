# Daily Activity Log

Entries record work actually performed. No hours are recorded because none were measured.

---
## Entry 1 – 2026-12-14

1. **Date:** 14 December 2026
2. **Activity performed:** Project initiation – environment inspection, requirements and design preparation, repository structure, initial logbook.
3. **Objective:** Establish a verified baseline and a documented design before writing application code.
4. **Technical work completed:**
   - Inspected the repository: empty, no commits, branch `ccr-96f4f7d5-y7fq1f`.
   - Looked for the project synopsis in the repository, `/mnt/user-data/uploads` and `/mnt/attach`: **not found** (ISS-001).
   - Checked tools: Node v22.23.5, npm 10.9.9, Git 2.43.0, Docker CLI 29.9.3 (daemon **not running**), Docker Compose v5.7.1, PostgreSQL 16.15 server and client binaries, Redis 7.0.15, Python 3.13, pandoc 3.1.3, LibreOffice 24.2.7.2. npm registry reachable (`vite` resolves to 8.4.2).
   - Wrote SRS v0.1, architecture, database design and Phase 1 plan.
   - Wrote `database/schema.sql` (15 tables) and `database/tests/schema_integrity.sql` (16 checks).
   - Loaded the schema into a temporary PostgreSQL 16.15 instance and ran the checks: 16 PASS, 0 FAIL.
5. **Tools and technologies:** PostgreSQL 16, psql, Mermaid (diagrams in Markdown), Git.
6. **Problems encountered:**
   - Synopsis not available (ISS-001).
   - First test run: PostgreSQL crashed because the scratchpad parent directory had mode 700 and the `postgres` OS user could not read its own data directory (ISS-002).
7. **Solutions implemented:** SRS marks every synopsis-dependent point `[SYN?]` and lists them in §10. Test database moved to `/var/tmp`, run again from a clean start, then removed.
8. **Outcome and learning:** Design baseline exists and the key integrity rules (idempotency, one completed payment per assessment, append-only audit chain) are proven at database level. Learned that offline receipt signing needs per-device keys plus a signed trusted-key list (TD-004).
9. **Evidence:** `testing-record.md` TR-001; files under `docs/` and `database/`. No screenshots (no UI yet).
10. **Next planned activity:** Obtain the synopsis and reconcile the SRS; scaffold npm workspaces (TypeScript, ESLint, Vitest); implement and unit-test the tax calculation engine (Phase 4 core) in `packages/shared`.
