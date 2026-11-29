# #60: backlog move 3, store identity and pages (#53, #56; #45 split out)

## Outcome

A store now records, for each document, the Zotero item it belongs to and where each of its PDF
pages starts. `cred_items` holds the parent item's key and library, the attachment key, and the
item's version and modification time when it was read. `crd_store_check()` compares that record
with Zotero now: `ok`, `changed`, `attachment_gone`, `trashed` (merged items go there), `missing`,
`no_library`, `not_recorded`. `cred_pages` holds each page's start in the stored text, so
`crd_search()` returns `item_key`, `library`, `page` and `page_end`. #45, the WAL-safe Zotero
read, was split into its own PR at the owner's word after the plan review
(`planning/archive/2026-11-issue-45-wal-snapshot/`); this branch merged it in. Not in this move:
matching documents on parent identity in `crd_store_update()` (a re-attached PDF is still dropped
and added).

What was learned is in `research/store-pages.md` and `research/zotero-sqlite.md`. In short:

- The markdown reader keeps no page break, so pages are located by text.
- Words counted in pdftools' order are not words in the stored text: pdftools interleaves a
  two-column page's columns line by line.
- `items.version` does not move for an edit that has not synced.

## Measurement

Page location, `data-raw/measure_page_starts.R` over 25 PDFs sampled from one library (891
pages). The first locator found 790 pages (88.7 %, median 93.2 % per PDF); the books came out
92.1, 86.0 and 65.4 %.

Code-check round 2 then showed the locator could place a start a whole column late on a
two-column page, with no wider range to show it. Each start is now checked against the previous
page's located end in the stored text:

- 734 pages (82.4 %, median 82.7 %); books 89.3, 62.6, 60.9 %.
- Hand check 10 of 10: the previous page's last words sit 4 to 18 words before each start.
- Round 3 removed the short-page allowance, and every figure re-ran identical.

Go/no-go was a median over 50 %, passed both times.

The aligner first took 61.7 s on a 355-page book: `gregexpr(perl = TRUE)` and `regmatches()`
each took 30 s on 657k characters. stringr gives the same positions, and the aligner takes 0.23 s.

Real store (4 PDFs, 66 pages): 43 located; 9 of 9 search hits inside their page range, the first
page exact in all 9; `crd_store_check()` read all 4 `ok`.

## Evidence

`research/store-pages.md` (method, numbers, wrong turns), `data-raw/measure_page_starts.R`,
`tests/testthat/test-store-pages.R`, `tests/testthat/test-store-check.R`; this directory's
`review-plan.md` and `review-round*.md` (four rounds, ending on a 79-claim enumeration,
`review-verdict.md`).

Closed by: the pull request for branch 60-backlog-move-3-store-identity-pages-and
