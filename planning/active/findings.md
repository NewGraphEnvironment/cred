# Findings — Backlog move 3: store identity, pages and a WAL-safe Zotero read (#60)

## Issue context

**If we do it:** each stored document carries its parent item, library and version, plus where each page starts, so a search hit names its item and page, and every store is rebuilt once for both. Builds read Zotero's latest commits even under WAL mode. **If we never do:** re-attaching a PDF reads as a drop and an add, hits are found by page through a second word search, and a build right after a sync can silently miss items. A downstream corpus repo is waiting on the identity and WAL work.

Planned from `planning/backlog.md`; waits on move 1, which also edits `R/store.R`. Run `/planning-init <this issue>`: one phase per batch, one PR. If the plan finds a batch, or one of its members, is more than one PR's work, it carries the first piece and files each other piece as its own issue naming move 3.

## Batch 7: Store document identity and page
Why here: both add a record per document at ingest and ask existing stores to be rebuilt, so one rebuild pays for both. Touches: `R/store.R`, `R/zotero.R`, `tests/testthat/test-store-build.R`, `tests/testthat/test-store-update.R`, `tests/testthat/test-zotero.R`. Gate: the new per-document tables or columns (stored data). Measure first whether the markdown reader's text can be aligned to pdftools' pages.

| issue | title |
|---|---|
| #53 | Identify a store document by its parent item, library and version |
| #56 | crd_search() cannot say which page a hit is on |

## Batch 8: WAL-safe Zotero read
Why here: it sits in the Zotero read layer that batch 7 extends. Touches: `R/zotero.R`, `tests/testthat/test-zotero.R`. Gate: export a guarded-copy reader, or only document quitting Zotero before a build.

| issue | title |
|---|---|
| #45 | Zotero 10's WAL mode: immutable=1 reads miss commits not yet checkpointed |


## Pre-plan probe: markdown text against pdftools pages (2026-11-28)

`ragnar::read_as_markdown()` (ragnar 0.4.0) vs `pdftools::pdf_text()` (3.9.1), anchor = the first 8
normalised words of each page, searched in the normalised markdown:

| PDF | pages | start anchor found | in order | mid-page 6-word anchor found (unique) |
|---|---:|---:|---|---:|
| allendorf & hard 2009 (two-column paper) | 8 | 3 | yes | 2 (2) |
| cleator et al. 2009 (report) | 30 | 25 | no | 25 (24) |
| RIC 2001 inventory standards | 170 | 132 | no | 130 (112) |

No form feed in any markdown text. Running heads repeat, which breaks a first-hit anchor's order:
the aligner needs anchors unique in the document and a longest-increasing-run filter.

## Zotero schema facts (live database on m4, read immutable, 2026-11-28)

- Header bytes 18-19 read `02 02` (WAL); a live `zotero.sqlite-wal` sits beside it.
- `items` has `version`, `synced`, `dateModified`, `clientDateModified`; 7,543 items, 104 with `synced = 0`.
- `libraries` carries its own `version`.

## Errors Encountered

| Error | Resolution |
|-------|------------|
| `test-zotero.R` failed only after `test-store-update.R` in one session | a new test's `on.exit()` lacked `add = TRUE`, replacing the mocks' deferred cleanup on the test frame; mocks leaked |
| `@` on a plain list errors in a test standing in for a store | use the offline ragnar store from `local_ragnar_store()` |
