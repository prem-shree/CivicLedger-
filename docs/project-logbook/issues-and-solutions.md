# Issues and Solutions

| ID | Date | Issue | Impact | Resolution | Status |
|---|---|---|---|---|---|
| ISS-001 | 2026-12-14 | Project synopsis not present in repository, `/mnt/user-data/uploads` or `/mnt/attach` | SRS cannot be checked against the primary requirements document; team/guide details unavailable | SRS built from master prompt; all dependent points tagged `[SYN?]` (SRS §10). Needs the synopsis to be supplied | **Open** |
| ISS-002 | 2026-12-14 | Test PostgreSQL crashed (`could not open pg_control: Permission denied`) | First integrity run aborted | Scratchpad parent dir is mode 700, so the `postgres` OS user could not traverse it. Used a `/var/tmp` data directory, re-ran from clean, deleted afterwards | Resolved |
| ISS-003 | 2026-12-14 | Docker daemon not running in sandbox | Compose stack cannot be run or tested here | Author Compose files later; validate on a Docker-enabled machine (Phase 10) | Open |
