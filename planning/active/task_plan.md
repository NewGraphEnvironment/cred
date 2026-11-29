# Task: Backlog move 3: store identity, pages and a WAL-safe Zotero read (#60)

**If we do it:** each stored document carries its parent item, library and version, plus where each page starts, so a search hit names its item and page, and every store is rebuilt once for both. Builds read Zotero's latest commits even under WAL mode. **If we never do:** re-attaching a PDF reads as a drop and an add, hits are found by page through a second word search, and a build right after a sync can silently miss items. A downstream corpus repo is waiting on the identity and WAL work.

## Context

A store names each document by its attachment path, so re-attaching a PDF changes its identity,
the library is not recorded, and an item merged away in Zotero goes unnoticed (#53). A store keeps
character offsets but no page numbers, so a hit has to be found again by a word search of the PDF
(#56). And Zotero 10 runs `zotero.sqlite` in WAL mode, which cred's `immutable=1` read cannot see
into: a build run soon after a sync can quietly use an older library (#45). This was confirmed on
this Mac: the header reads `02 02` and a live `-wal` sits beside the database. A downstream corpus
repo is waiting on #53 and #45. One rebuild of each store fills both #53 and #56. One branch, one PR.

## Decided at the gate (owner, 2026-11-28)

- **Store shape:** two new cred tables, keyed by origin id like `cred_sources`:
  `cred_items (origin_id, item_key, library, attachment_key, item_version, item_modified)`, where
  one origin can have several rows when one file sits under two parents, and
  `cred_pages (origin_id, page, start)`, one row per PDF page, with `start` NA where the page
  could not be located. Older stores do not have these tables, so their documents read NA until
  they are rebuilt. ragnar's own tables are left alone.
- **Item change:** record both `item_version` (Zotero's sync counter, which the downstream corpus
  compares against the Web API) and `item_modified` (`dateModified`, which also moves on a local
  edit that has not synced). Finding: `items.version` does not move for an unsynced edit, which
  shows as `synced = 0`.
- **WAL read:** a guarded copy, exported. When a non-empty `-wal` sits beside the database, every
  cred read takes a guarded copy. With no `-wal`, the read stays immutable as it is today.
- Mechanism decided here, not asked:
  - Batch 8 runs first, because batch 7's identity queries read through it.
  - `library` is stored as `"user"` or the groupID as text, the same form the `library` argument
    takes.
  - The exported reader is `crd_zot_snapshot()`, and the resolve check is `crd_store_check()`.
  - Pages are located by an aligner that admits what it cannot place (Phase 2B), and
    `page`/`page_end` give the range a passage can lie on.
  - `item_version`/`item_modified` record values at ingest. A document kept by an update that has
    no identity record gets its current values, and the update says so, just as it already does
    for md5.
- **Not in scope, and said in the PR:** making `crd_store_update()` match on parent identity. A
  re-attached PDF is still dropped and re-added, as before. This move records identity; it does
  not change how documents are matched. `crd_search()`'s `citation_key` still resolves through
  live Zotero by attachment key.
- **Probe before planning** (`ragnar::read_as_markdown()` vs `pdftools::pdf_text()` on 3 real
  PDFs, matching the first 8 words of each page): 3/8, 25/30 and 132/170 page starts matched, the
  order broke where running heads repeat, and the markdown holds no form feeds. Alignment works in
  part, so pages are stored with NA where they cannot be located, and search returns a range.

## Phase 1: Batch 8, WAL-safe Zotero read (#45)

**Split into its own PR at the owner's word (2026-11-28, after the plan review):** branch
`45-wal-safe-zotero-read`, PR #68, four code-check rounds (its archive directory
`planning/archive/2026-11-issue-45-wal-snapshot/`). This branch merges that branch in, then
`main` once #68 merges. #60 stays open until this branch's PR merges.


- [x] Before building: `bash "$T/skills/_shared/members_check.sh" <origin> 60 <branch> --batch 8` (T from `soul_published_tree`); on a non-zero exit or any line but `FREE`, build nothing of this batch: write it under `## Open decisions` and stop
- [x] Tests first (`test-zotero.R`):
  - the issue's reprex as a fixture (an RSQLite WAL database with an un-checkpointed insert):
    `.crd_zot_connect()` sees both rows;
  - with no `-wal`, the read is still immutable;
  - a copy whose mtime or size moves during the copy is retried, then refused with class
    `cred_zot_snapshot_unstable`;
  - `crd_zot_snapshot()` returns one self-contained `zotero.sqlite` (WAL checkpointed into it)
    holding the committed rows;
  - `.crd_zot_key_from_path()` sees `-wal` commits too
- [x] `R/zotero.R`:
  - add `crd_zot_snapshot(zotero_dir, dest)`: copy `zotero.sqlite` and `-wal`, keep the pair only
    when both files' mtime and size held across the copy (a few tries), checkpoint the copy into
    one file, and return its path;
  - `.crd_zot_connect()` uses the snapshot when a non-empty `-wal` exists, opens the copy
    read-only, and removes it on disconnect (the caller's `on.exit`);
  - `.crd_zot_key_from_path()` stops opening its own immutable connection (`R/zotero.R:439`) and
    goes through the same path
- [x] Roxygen (`@examples` on the toy database), `_pkgdown.yml` reference entry (none needed: the site has no reference index), update the `immutable` wording in `crd_zot_src_lookup()` docs
- [x] Real check on this Mac: the `items` count through `crd_zot_snapshot("~/Zotero")` ≥ the immutable read's, with the `-wal` present: 7,543 = 7,543 items, same last change; the live 98 KB `-wal` touched no `items` row that day, so the fixture tests carry the proof

## Phase 2: Batch 7, store document identity and page (#53, #56)

- [x] Before building: `bash "$T/skills/_shared/members_check.sh" <origin> 60 <branch> --batch 7`, same rule as above

**2A. Identity (#53)**

- [x] Fixture: add `version`/`dateModified` to `zot_schema` (helper-zotero.R) and to the toy database (`data-raw/make_toy_zotero.R`, regenerate `inst/extdata/zotero.sqlite`); `test-zotero.R`'s schema check then covers them
- [x] Tests first:
  - `.crd_zot_pdf_sources()` returns `item_key`, `library`, `attachment_key`, `item_version` and
    `item_modified` for the collection path and the key path (a group library and My Library);
  - build writes `cred_items`;
  - update writes it for added and replaced documents, keeps it for kept ones, records a kept
    document with no record as it is now and says so, and drops rows for removed documents;
  - the compaction carries the table;
  - an older store with no table still connects and searches
- [x] `R/zotero.R` / `R/store.R`:
  - carry the identity columns from `.crd_zot_attachments()` and `.crd_zot_pdf_sources()` through
    `.crd_store_sources()`; the build and update return values stay `(citation_key, src_path)`;
  - add `.crd_items_read()`/`.crd_items_write()` alongside `.crd_sources_*`; build and update write
    them, and a write failure costs the record, not the store, as `cred_sources` does
- [x] `crd_store_check(store, zotero_dir)`, exported (`library` dropped: each row carries its own; review gap 9) (path or connected store, read-only,
  needs DBI and duckdb only): one row per (document, item) with `status` ∈ `ok`, `changed`
  (version or dateModified moved), `trashed`, `missing` (the key no longer resolves in its
  library), `no_library` (the recorded library is not in this Zotero) and `not_recorded`. A merged-away item reads `trashed`. Tests on the multi-library fixture.
- [x] `crd_search()` adds `item_key` and `library` after `citation_key`, from `cred_items` by
  origin id; NA where the store has no record, joined with `/` where one file has two parents.
  Update the empty-result tibble and `@return`.

**2B. Pages (#56)**, reordered and corrected by the plan review (`review-plan.md`)

- [x] Aligner first, unit-tested on strings: for each pdftools page, take a word window that
  begins within the page's first 30 words (past a running head) and occurs exactly once in the
  normalised document text; map it back to the raw offset; keep the longest increasing run of
  located pages; every other page NA. So `start` is the page's start to within those words
  (review blocker 3); a hit on a page's first words can read one page early, said in the
  research file and `?crd_search`.
- [x] pdftools fallback: starts from each page normalised on its own (as `MarkdownDocument()`
  normalises: line ends, trailing whitespace) plus 2, asserted equal to the stored text, NA where
  not (review blocker 2). Never `ragnar:::`.
- [x] Measure, as go/no-go, in `research/store-pages.md`: the aligner over ≥ 20 real Zotero PDFs
  (single- and two-column, reports and books), share of pages located per PDF, and a hand check
  of 10 located starts against the PDF. Rule: pages ship whatever the coverage (an unlocated page
  widens the range, it never misplaces a hit); if the median share located on markdown-read PDFs
  is under 50 %, ask the owner before Phase 3 whether to read PDFs for chunking through pdftools. **Result:** median 93.2 % (790 of 891 pages, 25 PDFs); books 92.1, 86.0, 65.4 %; hand check 10 of 10 at their page. Go. Re-measured after code-check round 2 added the start check: 82.4 % (734 of 891), median 82.7 %; books 89.3, 62.6, 60.9 %; hand check 10 of 10. Still go.
- [x] `.crd_ingest_prepare()` takes a page reader (default `pdftools::pdf_text`, a seam for the
  tests) and writes page rows to its own `pages-*.tsv`; `.crd_ingest_notes()` reads only
  `notes-*.tsv` (review blocker 1); pages are written on the embed-failure return too (gap 5);
  the aligner joins prepare's `baseenv()` environment (gap 6). `.crd_store_ingest()` returns
  `pages` for ingested documents only, and its mocks gain it.
- [x] Build and update write `cred_pages`: an update deletes rows for removed and replaced
  documents and adds the newly ingested ones; documents an older store kept have no rows.
- [x] `crd_search()` adds `page` and `page_end`: the first and last PDF page the passage can lie
  on, from the located starts around its `start` and `end`; NA where the document has no rows;
  the PDF page, not the printed one.
- [x] Tests: the aligner on reordered and running-head text; prepare with an injected page
  reader on documents long enough to chunk several times, through `ragnar_retrieve()` (#27), a
  hit on a located page reporting it and one on an unlocated page reporting a range holding it;
  the fallback starts on CRLF and trailing-whitespace text.

## Phase 3: Docs, real-store check, close-out

- [x] Real check on this Mac (4 PDFs, 66 pages, 45 located; 9 of 9 hits inside their range, first page exact in all 9; `crd_store_check()` 4 `ok`): build a small store from a real collection (markitdown + Ollama).
  `crd_search()` page ranges are checked against the PDF for 5 hits, and `crd_store_check()` gives
  `ok` on it. Record the result in `research/store-pages.md`.
- [x] `CLAUDE.md`:
  - architecture lines (zotero.R, store.R, tests);
  - Zotero Integration: the snapshot read, `items.version` semantics;
  - revise "A ragnar store cannot fill `page_or_section`" and "`crd_search()` must never promise
    a page number". Grep the sentence across CLAUDE.md, `R/`, `research/` and tests, not just
    this one instance.
- [x] `README.Rmd` / `devtools::build_readme()` (the WAL wording came with #68; nothing else in the README names these functions) for any wording the move changes (review gap 10)
- [x] `research/zotero-sqlite.md` (WAL, `version`/`synced`/`dateModified`), `research/README.md` index row for `store-pages.md`
- [x] NEWS bullet under the development heading: rebuild stores to fill identity and pages
- [x] `devtools::document()`, `pkgdown::check_pkgdown()`, `lintr::lint_package()` (0 lints), `devtools::test()`, `devtools::check()`
- [ ] `/planning-archive`, then `/gh-pr-push` (body: #53, #56 and #60 closed by this PR; #45 is PR #68's; `Bump: minor`)

## Validation

- [x] Tests pass (452, 0 failed, 0 warnings; `devtools::check()` 0 errors, 0 warnings, 3 notes that predate the branch)
- [x] `/code-check` clean (once over the branch, `/code-check branch`): four rounds, ended on an enumeration of 79 claims (`review-verdict.md`)
- [x] PWF checkboxes match landed work
- [ ] `/planning-archive` on completion

How each change is proved:
- **WAL:** the issue's reprex as a test, plus the live `~/Zotero` count comparison.
- **Identity:** fixture tests over two libraries, trashed and missing parents; the update parity
  test (an update holds what a fresh build holds) extended to `cred_items`.
- **Pages:** aligner unit tests; an offline end-to-end test that goes through `ragnar_retrieve()`;
  the measured coverage and hand check in `research/store-pages.md`; the real-store check of 5 hits.
- **Every guard:** restore the bug and watch the test go red (code-check).

