# Progress — Backlog move 3: store identity, pages and a WAL-safe Zotero read (#60)

## Session 2026-11-28

- Plan-mode exploration — phases approved by user
- Created branch `60-backlog-move-3-store-identity-pages-and` off origin/main
- Scaffolded PWF baseline from issue #60 with approved phases
- Next: start Phase 1

## Phase 1, 2026-11-28

- Completed: `crd_zot_snapshot()` (guarded copy of the database and its `-wal`, folded into one rollback-mode file), `.crd_zot_connect()` taking it when a non-empty `-wal` exists, `.crd_zot_disconnect()` removing it, `.crd_zot_key_from_path()` through the same path; WAL fixture (`zot_wal()`) and 10 tests; mutation (`.crd_zot_has_wal()` always FALSE) turns the two read tests red
- Real check: live `~/Zotero` snapshot 7,543 items = immutable read (the live `-wal` touched no `items` row)
- Next: Phase 2, batch 7
