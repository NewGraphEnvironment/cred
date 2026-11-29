# Code check, round 3 (#60: #53 item identity, #56 page starts, on top of #45)

## Checklist read

- code-check.md: the prose of every H3 under `## Mechanisms` (all fourteen, `|` table rows skipped), "A guard's scope, escape hatches, and remedies" in full. Rules that stand alone and Security: index lines only (none names a shape this diff uses beyond those mechanisms); not read: 22 headings.
- code-check-r.md, read by heading: "`ifelse()` with an all-NA test returns a logical vector", "`match()` treats NA as a matchable VALUE", "`data.frame()` recycles a scalar against a zero-length column", "`paste()` with a zero-length argument returns length ONE", "A `function(...)` mock hides arguments the real callee no longer accepts", "Under `R CMD check`, tests run from a temp dir against the INSTALLED package", "A `pkg::` call in a test passes `devtools::test()` and fails `R CMD check` if `pkg` is undeclared", "`sort()` and `order()` collate by `LC_COLLATE`", "duckdb refuses a parent delete in the transaction that deleted its children", "testthat counts an uncaught error under `error`, not `failed`" (10 read); the rest by index line only (about 150 not read).
- code-check-shell.md: index only (the diff has no shell); about 120 headings not read.
- code-check-spatial.md: index only (no spatial code); about 140 headings not read.

Probes run in a detached worktree of HEAD (db073a5), removed afterwards: test-store-pages.R (13 blocks), test-store-check.R (6), test-zotero.R (51), test-store-update.R (44), test-store-build.R (23) under `NOT_CRAN=true` `testthat::test_file()`: 0 failed, 0 error, 0 skipped. `tools:::.check_packages_used_in_tests()`: empty. Ad hoc probes of `.crd_page_starts()` / `.crd_page_range()` are quoted where they settle a row.

## The mechanism

Rounds 1 and 2 found the same shape each time: **a guarantee stated about the artifact the user consumes (the stored text a chunk's offsets index; the attachment a document was read from) while the code measures a neighbouring artifact (pdftools' page text and its word order; the parent item's version)**. The two agree on the common case (single-column pages, an attachment edit that happens to touch the parent), so the stated bound reads as true. Round 2's instance was the "29 words into its page" bound counted in pdftools order. Places the mechanism reaches in this diff:

| where a quantity is taken from pdftools / the parent, and applied to the stored text / the document | verdict |
|---|---|
| start window "within the first 30 words" (pdftools order) | now only a search rule; the stored-text gap check is what any bound rests on. Holds |
| end window "within the last 30 words" (pdftools order), used as the previous page's located end in the stored text | claims name only the *located* end; a located end early in the stored text makes the gap fail (conservative). Holds |
| walk-past allowance `allow <- allow + nw[q]` (R/store.R:2174), words of a short page counted in **pdftools'** text, added to a gap counted in the **stored** text | **false bound, finding 1**: where the stored text lacks a short page's words, a start is kept up to 30 + those words late |
| short-page test `nw[q] < window` (pdftools words) | decides only whether to walk; a long page with no unique end window makes the next page NA. Conservative, holds |
| exact starts summed from each pdftools page normalised alone | checked by `identical()` against the stored text before use (R/store.R:2105). Holds |
| `crd_store_check()` `changed` from the parent's version / dateModified | round 1 narrowed the claim to the item; attachment checked only for liveness, and the docs say so. Holds |

## Findings

- **[severity: fragile]** R/store.R:2170-2179 (with the claims at R/store.R:1542 and man/crd_search.Rd:70, R/store.R:2161-2165, NEWS.md:16-17, CLAUDE.md:243-247, research/store-pages.md:43-44) — the bound the branch states, "a page counts as located only where the stored text reaches its start within 30 words of the previous page's end", and research's "the only words a search can put on the wrong page are the few between ... (at most 30 ...)", do not hold when a page too short to anchor sits between. The walk-past adds that page's word count, taken from **pdftools'** text (`nw[q]`), to the allowance for a gap measured in the **stored** text. Where the stored text does not hold those words (the markdown reader dropped text pdftools reads), the allowance is spent on the next page's own words instead, so its start can be kept up to 30 + (words of the walked pages) late. That is the round-2 defect (a start placed a column late, its column read as the earlier page) coming back through the allowance. Reproduced: page 1 of 60 words, page 2 "Figure three location map of area" (6 words) missing from the stored text, page 3 two-column with a 35-word left column of 5-word lines. `.crd_page_starts()` gives `1 NA 408 724`, page 3's true start is 233, 35 words of page 3's body come before its located start, and a passage at the top of page 3 reads `page 1, page_end 2`, a range that leaves out its real page. With page 2's words present in the stored text the same pages give `1 NA NA 759` (page 3 correctly NA). The code comment at R/store.R:2165 ("checked against the stored text, it cannot") and the "at most 30" in research are the claims that are false. `.crd_page_starts()`'s own roxygen ("allowing for pages too short to anchor, walked past") is accurate but gives no number, and none of the user-facing copies (crd_search roxygen, NEWS, CLAUDE.md) mention the walk at all. It needs the markdown reader to drop text pdftools reads, which is uncommon, so this is a corner. But the round-2 fix exists to close exactly this failure, and the stated number is the one a user would rely on.
  - **Rule:** code-check.md "One fact derived twice" ; code-check.md "A guard's scope, escape hatches, and remedies"

No other finding. Every other claim in the enumeration below holds, or holds within a stated scope.

## Enumeration of claims (terminating table)

Taken by construction: every sentence the branch added or changed (new-since-68.diff) that says what the code does, plus copies elsewhere of a fact it changed. #45's snapshot claims were reviewed in #68 and are listed once as carried. "Holds" names the code line or test that makes it true.

### R/store.R

| # | claim (paraphrased) | verdict |
|---|---|---|
| S1 | `.crd_search_items`: `NA` where the store holds no record; a document's distinct values joined by `/` | holds: `is.null(rec)` early return; `paste(unique(v[!is.na(v)]), collapse="/")`; test "a search joins a file's two items with /" |
| S2 | `.crd_search_pages`: `NA` where the store holds no pages for the document | holds: `intersect(unique(ids), rec$origin_id)` loop leaves the rest NA |
| S3 | crd_search `item_key`, `library`: recorded parent key, `"user"` or groupID; together they identify it; `NA` for a pre-#53 store until rebuilt; two items joined by `/`; crd_store_check says whether still there and unchanged | holds: `.crd_items_of` and `.crd_zot_identity`; tests "a search names the item and library", "an older store with no item record still searches". (An update also fills a pre-#53 store; "until rebuilt" is one route, not false) |
| S4a | crd_search `page`/`page_end`: the PDF's own page counted from 1, not the printed number | holds: `seq_along(st)` over `pdf_text()` pages |
| S4b | located pages around a passage give its pages; an unlocated one widens the range | holds: `.crd_page_range`; test "a passage's page range comes from the starts around it" |
| S4c | "a page counts as located only where the stored text reaches its start within 30 words of the previous page's end" | **false** where a walked short page's words are missing from the stored text (finding 1) |
| S4d | the words between read as the earlier page | holds (range [q, p-1]); test "a page located past its running head puts the head's words on the page before" |
| S4e | `NA` for a document not read from a PDF, and for a pre-#56 store until rebuilt | holds: `tryCatch(pages(path), error = NULL)`; test "writes none for a file with no pages"; `.crd_pages_read` NULL |
| S5 | `.crd_zot_collection_pdfs` @return carries the identity columns | holds: `.crd_zot_pdf_sources`; test "a collection's sources carry each member's identity" |
| S6 | `.crd_ingest_prepare` `pages`: read for starts, written to a `pages-*.tsv`, and the fallback reader | holds: R/store.R prepare body |
| S7 | prepare comment: pages written before any return; an unembedded document is still ingested; a non-PDF writes none; a failure costs the pages only | holds: write precedes `markdown_chunk`; both `tryCatch`es; tests "prepare writes pages when the embedding service fails", "writes none for a file with no pages" |
| S8 | `.crd_page_starts`: a `window`-word run beginning within the first `lead` words, unique in the text | holds: `first <- seq_len(min(lead, m))`, `once` |
| S9 | out-of-order pages dropped by the longest increasing run | holds: LIS block; test "pages read out of order keep only the increasing run" |
| S10 | words counted in pdftools order, so each start is checked against the previous page's located end, dropped if more than `lead` words after it, short pages walked past | holds as worded (the walk is named); its consequence is finding 1 |
| S11 | the first page starts at 1 / "the first page is never NA" (`.crd_page_range` @param) | holds: `out[1L] <- 1L`; no start can be below 1, ties in the LIS pick the earliest index. Probe with a dropped cover page: `1 NA 353 705` |
| S12 | exact: pages normalised as `MarkdownDocument()` does, summed, checked against the text, located on a mismatch | holds: `identical(paste(norm, collapse="\n\n"), doc)`; test "the pdftools text gets exact starts" |
| S13 | runs in a mirai worker; base R, `stringr::`, `ragnar::` only | holds: body; `environment(page_starts) <- baseenv()`; test "the page functions are self-contained"; stringr is in Imports |
| S14 | comment: stringr took a tenth of a second where `gregexpr` + `regmatches` took 30 s | measured on the developer's machine; not re-run |
| S15 | comment: a page starts at its earliest unique start window; its located text ends at its latest unique end window | holds: `order(page, from)` / `order(page, -from)` then `!duplicated` |
| S16 | comment R/store.R:2161-2165: "within `lead` words ... checked against the stored text, it cannot [sit a column into it]" | **false** in the walk-past corner (finding 1) |
| S17 | comment: a page too short to anchor is walked past, its words allowed for | holds; test "a page too short to anchor, such as a figure, does not cost the next its start" |
| S18 | `.crd_page_range`: from the last located start at or before `start` through the page before the first located start after `end`; exact when every page around is located | holds: `findInterval` arithmetic; test "a passage's page range" |
| S19 | `.crd_ingest_pages` @return `origin`, `page`, `start` (NA unlocated) | holds: parsed from the right, so a tab in a path survives |
| S20 | `.crd_store_ingest` @return `pages` for ingested documents only | holds: `pages[pages$origin %in% docs, ]` |
| S21 | `.crd_items_cols` "one source of truth for the table and its rows" | holds for the DDL, the SELECT and `.crd_items_rows`; `.crd_items_write`, `.crd_items_of`, `.crd_items_empty` and crd_store_check's bare rows re-list the six columns by hand and agree today (write checks names). No defect |
| S22 | `.crd_items_read`: by origin id, parent key + library, attachment, version and modified as read; one row per item for a linked file | holds: `.crd_items_of` dedupes on (origin_id, item_key, library) |
| S23 | `.crd_items_write`/`.crd_pages_write` replace the whole record, refuse a repeated row and a missing origin | holds: `CREATE OR REPLACE` in a transaction; test "the item record refuses a repeated item and a row with no origin" |
| S24 | `.crd_pages_read`: one row per PDF page; NULL start for an unlocated page | holds |
| S25 | build warning: with no item record crd_search names no item and crd_store_check reports every document not recorded | holds: test "a store with no item record reads as not recorded throughout" |
| S26 | build warning: with no page record crd_search returns no page | holds: S2 |
| S27 | crd_store_update "What it records": a newly read document takes its item now; a kept one keeps version and modified; a pre-#53 kept document recorded now, and the update says so; a pre-#56 one has no pages until read again | holds: `new_items()`; tests "an update keeps a kept document's version", "a store built before item records gets them"; `kept_pages` from `old_pages` only |
| S28 | update comment: a parent the record lacks (older store, attachment moved) is taken now and counted in "unrecorded" | holds: `sum(!fresh & is.na(m))` (it counts (document, item) rows, which the message calls documents; it says nothing false about what is recorded) |
| S29 | update comment: the pages of every kept document as recorded, and of each newly read one | holds: replaced documents are in `dropped`, so no (origin_id, page) collides; test "An update that replaces the document records its pages again" |
| S30 | update: a version that moved on a kept document alone does not rewrite the store | holds: `same_items(kept_items)`; test asserts "Store is current" |
| S31 | crd_store_check: store opened read-only; Zotero read as crd_zot_src_lookup reads it; only DBI and duckdb needed, not ragnar or Ollama | holds: `read_only = TRUE` for a path (a connected store is not reopened); `.crd_zot_connect`; no ragnar call |
| S32 | one row per document and item, in `origin` order | holds: `order(..., method = "radix")`; test compares with `sort(method = "radix")`; duckdb returns UTF-8-marked strings, so radix accepts non-ASCII (probed) |
| S33 | `citation_key` now, `NA` where none or not found | holds: `now$citation_key[hit]` |
| S34 | `item_version`/`_now`, `item_modified`/`_now` (UTC; moves with an unsynced edit) | holds per research/zotero-sqlite.md's measurement (not re-run) |
| S35 | statuses ok / changed / attachment_gone (trashed, deleted, moved; a replaced PDF is a new attachment) / trashed (merged items go there) / missing / no_library / not_recorded | holds: the `ifelse` chain; test "each document's item is checked against Zotero now" reaches all seven (attachment moved: ATT00221 under another item; attachment trashed: ATT00129) |
| S36 | comment: (library, key) finds one item or none | holds: Zotero's `UNIQUE (libraryID, key)` on items |
| S37 | comment: every column built at full length | holds: `rep(..., length(bare))` |
| S38 | `crd_store_build()` and `crd_store_update()` return `citation_key`, `src_path` only | holds: column subset at both returns |

### R/zotero.R

| # | claim | verdict |
|---|---|---|
| Z1 | crd_zot_snapshot roxygen: crd_store_check takes a snapshot when the log has commits | holds: crd_store_check calls `.crd_zot_connect` |
| Z2 | `.crd_zot_library_name`: `"user"`, a groupID as text, `NA` for a feed | holds |
| Z3 | `.crd_zot_identity`: key and library are the identity; `version` the sync counter an unsynced edit leaves; `dateModified` UTC | holds per research (not re-run); test "a store source carries its parent's key, library, version and attachment" |
| Z4 | #45 snapshot claims (carried) | reviewed in #68 |

### NEWS.md

| # | claim | verdict |
|---|---|---|
| N1 | build and update keep key, library, attachment, version, modified; crd_search returns item_key/library; crd_store_check says trashed (merged), missing, changed, attachments gone | holds (S3, S27, S35) |
| N2 | "located only where its start follows the previous page's end within 30 words of the stored text" | **false** in the walk-past corner (finding 1) |
| N3 | 82.4 % of pages located across 25 sampled PDFs | internally consistent: 734 / 891 = 82.4 % (research) |
| N4 | four new columns at the stated positions; a pre-release store returns NA in all four and reads not recorded until rebuilt; update records the items of kept documents but reads no page without reading the document again | holds: tibble order and test `names(res)[1:4]`; S27 |

### CLAUDE.md repo section

| # | claim | verdict |
|---|---|---|
| C1 | architecture and test-tree lines | holds |
| C2 | snapshot bullet | carried from #68 |
| C3 | identity bullet: what cred_items keeps; version vs dateModified; update keeps kept values per parent still held and takes a new parent now; merged items read `trashed`; a dead attachment reads `attachment_gone`; an attachment edit moving the parent's version is unmeasured | holds (S27, S35) |
| C4 | pages bullet: 8-word window within the first 30 words, unique; longest increasing run; NA where not located | holds |
| C5 | "a PDF read with pdftools gets exact starts" | holds in practice: exact unless the identity check fails, then located (safe direction); stated without the condition the roxygen gives |
| C6 | "A start is kept only where the stored text reaches it within 30 words of the previous page's located end" | **false** in the walk-past corner (finding 1); the walk is not mentioned |
| C7 | 82.4 % of 891; a pre-#56 store gives none until rebuilt | consistent; an update reads pages only for documents it reads again, which agrees |

### research/store-pages.md, research/README.md

| # | claim | verdict |
|---|---|---|
| R1 | offsets are 1-based code points; no form feed in the reader's text; MarkdownDocument normalisation | given as measured facts; consistent with the code |
| R2 | how a page is located; the running head never anchors alone | holds (S8; test "a repeated running head does not anchor a page") |
| R3 | the two-column account; "a page too short to anchor ... is walked past, its words allowed for" | holds |
| R4 | "The only words a search can put on the wrong page are ... (at most 30 ...)" | **false** in the walk-past corner (finding 1) |
| R5 | 891 pages, 734 located 82.4 %; median 82.7 %; lowest 36.4 % (11 pages) and 37.5 % (8 pages); 790 (88.7 %) before the check; 56 dropped | internally consistent: 4/11, 3/8, 790/891, 790 − 734 = 56 |
| R6 | books 89.3 / 62.6 / 60.9 % of 355 / 486 / 599 pages (92.1 / 86.0 / 65.4 before) | consistent (each fell under the check); not re-runnable |
| R7 | hand check: ten starts with page p-1's last words 4 to 18 words before | consistent with a gap of 30 or less |
| R8 | real store: 43 of 66 pages (65 %), nine hits inside their range, four documents `ok` | consistent; not re-runnable |
| R9 | cost 0.23 s for 355 pages; pdftools read as well as the reader | not re-runnable; the second holds (prepare body) |
| R10 | README index row "82.4 % of 891 pages" | consistent |

### research/zotero-sqlite.md

| # | claim | verdict |
|---|---|---|
| ZS1 | WAL section | carried from #68 |
| ZS2 | `items.version` is the library's sync counter set on upload, an unsynced edit reads `synced = 0` (104 of 7,543); `dateModified` UTC; identity is key + library; `itemID` is machine-local | measured on the developer's database; not re-runnable; consistent with `.crd_zot_identity` |

### Tests, helpers, data-raw

| # | claim (test name or comment) | verdict |
|---|---|---|
| T1 | test-store-pages "each page is found where it starts", "a repeated running head ...", "a page located past its running head ...", "a page whose words begin past the lead, or never appear, is NA", "a page too short to anchor ...", "pages read out of order ...", "a passage's page range ...", "self-contained" | hold (all pass) |
| T2 | "a two-column page is never placed a column late: its start is NA, its range widens" | holds for its fixture: probe gives starts `1 NA NA NA` |
| T3 | "the pdftools text gets exact starts": comment "the same text, located rather than summed, puts no page out of place" | vacuous: every fixture page has fewer than 8 words, so the located starts are `1 NA NA`. With long pages after a form feed the located start is one character after the exact one (probe: exact 233, located 234), which `loc <= got` would refuse. A test comment, no code consequence |
| T4 | "prepare writes each page's start to a file of its own, never to the notes"; "prepare locates pages ... writes none for a file with no pages"; "prepare writes pages when the embedding service fails" | hold |
| T5 | test-store-check: all six names | hold |
| T6 | test-store-update item and page tests, including "Page 4 follows the lost page 3, so it is not vouched for either; page 5 ... is located" | hold |
| T7 | test-zotero identity tests | hold |
| T8 | helper-store `.crd_test_sources` doc; `.crd_test_pages` "base R only, in baseenv()" | hold |
| T9 | helper-zotero comment on `version` / `modified` being fixed | holds |
| T10 | make_toy_zotero: fixed dateModified, version 0 for a never-synced My Library | holds; the toy schema check in test-zotero.R passes |
| T11 | measure_page_starts.R: reads as the build does (reader, else pdftools); prints by sample index, never by file name | holds: `exact <- is.na(md) || !nzchar(trimws(md))` matches prepare's fallback test; `pdf = length(rows) + 1L` |

index, diff and changed files read from file
