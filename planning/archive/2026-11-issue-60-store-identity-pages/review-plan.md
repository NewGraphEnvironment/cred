# Plan review for #60 (Plan agent, spawned 2026-11-29T05:38Z, returned after Phase 1 landed)

Read-only review of `task_plan.md` against the issues and the code at b4edfb4. Each finding with
its verdict. Fixes land as follow-up commits; they are tracked in `task_plan.md`.

## Blockers

1. **Page rows would be read as notes**: `.crd_ingest_notes()` reads every `*.tsv` in
   `notes_dir`. Confirmed (`pattern = "[.]tsv$"`). Fix: page files `pages-*.tsv`, notes reader
   narrowed to `^notes-`.
2. **pdftools fallback starts are not raw page lengths plus `\n\n`**: `MarkdownDocument()`
   normalises line ends and trims trailing whitespace (Dickhout 2015: 42,111 pasted characters vs
   35,634 stored). Accepted. Fix: starts from each page normalised on its own, plus 2, asserted
   equal to the stored text, NA where not. To re-measure in 2B.
3. **An anchor is not a page start**: a window from the middle of a page gives an offset inside
   it. Accepted. Fix, within the approved `(origin_id, page, start)` shape: accept only windows
   that begin within the page's first 30 words (past a running head), so `start` is the page's
   start to within those words. Pages with no such window get NA. The residual error, a hit on a
   page's first words reported one page early, goes in the research file and `?crd_search`.

## Gaps

1. Test mocks for `.crd_zot_key_pdfs` and `.crd_store_ingest` need the new columns and `pages`.
   Accepted.
2. Whether identity alone makes an update write. Already handled: `same_items()` is part of both
   "Store is current" exits.
3. Kept documents' rows after a merge. Already handled: the record is rebuilt from the current
   parents, with version and modification time kept only for (origin, item, library) rows already
   recorded. A merged-away item reads `trashed` in `crd_store_check()`, as documented.
4. `.crd_zot_key_from_path()` stops failing softly. Accepted. Fix: an unstable snapshot during a
   search falls back to the immutable read with a warning, rather than failing `crd_search()`.
5. Pages on the embed-failure path (prepare returns early, ragnar still ingests). Accepted: pages
   are written before that return; pages of documents not ingested are filtered out.
6. Aligner environment must be `baseenv()` and passed in `list2env`. Accepted (already planned).
7. Two parents means a linked file only. Accepted: the `/` join is tested through
   `.crd_search_items()` on a hand-made record.
8. Identity missing in both resolver paths. Already handled: `.crd_zot_identity()` is joined by
   attachment parent in `.crd_zot_pdf_sources()`, which both paths share.
9. `crd_store_check(library=)` was unclear. Dropped the argument: each row carries its own
   library. A recorded library absent from this Zotero gets its own status, `no_library`.
10. `_pkgdown.yml` step. Already dropped (no reference index). Accepted: README.Rmd wording and
    `devtools::build_readme()` added to Phase 3.
11. Toy regeneration rewrites binaries. Handled: the PDF and docx were checked out again.

## Ordering

1. Aligner first, then the measurement as go/no-go, then wiring into `prepare`. Accepted.
2. `crd_search()` output changes in 2A and 2B. Fine: one function, two commits.

## Acceptance

1. "The anchor text appears at that offset" is circular. Accepted: dropped; the hand check
   stays.
2. No coverage threshold. Accepted: the rule is written into 2B.
3. Live WAL check "≥" is weak. Accepted: compare the snapshot with a non-immutable `mode=ro` read
   of the live database, which replays the log.
4. Update parity on `cred_items` only passes because versions never move. Accepted: parity
   compares (origin_id, item_key, library, attachment_key); `crd_store_update()`'s help
   qualifies the claim for versions.
5. `grDevices::pdf()` end-to-end may not be feasible. Accepted: `prepare` takes a page reader
   (default `pdftools::pdf_text`), and the end-to-end test injects known page texts.

## Scope

Split #45 into its own PR now. A scope fork: put to the owner.
