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

## Phase 2A, 2026-11-28

- Plan review returned (`review-plan.md`): 3 blockers, 11 gaps, all accepted or already handled; corrections folded into 2B and Phase 3. Its scope finding split #45 out (owner's word): PR #68 from `45-wal-safe-zotero-read`, four code-check rounds, three findings fixed there
- Completed 2A: `.crd_zot_identity()`; sources carry item key, library, attachment, version, dateModified; `cred_items` written by build and update (kept documents keep their ingest-time version per current parent; an older store's first update records them as now, and says so); `crd_store_check()`; `crd_search()` returns `item_key` and `library`; toy database and fixture gain `version`/`dateModified`
- Error logged: an `on.exit()` without `add = TRUE` inside `test_that()` dropped the mocks' cleanup, so they leaked into the next file
- Next: merge `45-wal-safe-zotero-read` in, then 2B

## Phase 2B, 2026-11-29

- Merged `45-wal-safe-zotero-read` in (the reviewed WAL code) before going on
- Completed 2B: `.crd_page_starts()` (anchors in a page's first 30 words, unique in the document, longest increasing run; exact starts for the pdftools fallback after normalising as `MarkdownDocument()` does), `.crd_page_range()`; prepare writes `pages-*.tsv` (notes read only `notes-*.tsv`), also on the embed-failure return; `cred_pages` written by build and update; `crd_search()` returns `page`/`page_end`
- Measured (`data-raw/measure_page_starts.R`, `research/store-pages.md`): go
- Next: Phase 3
