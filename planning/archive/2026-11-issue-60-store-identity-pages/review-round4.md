# Code check, round 4: the closing enumeration (#60: #53 item identity, #56 page starts, on top of #45)

## Checklist read

- code-check.md: the prose of every H3 under `## Mechanisms` (all fourteen; `|` table rows skipped). Read closely for this round: "A guard's scope, escape hatches, and remedies", "Restore the bug and prove the guard fires", "One fact derived twice", "A fixture that cannot reach the failure mode", "A proxy is not the property", "Verification that reads its own output". Rules that stand alone and Security: index lines only. None of them names a shape this diff uses beyond the mechanisms. 22 headings not read.
- code-check-r.md, read by heading: "`match()` treats NA as a matchable VALUE", "`data.frame()` recycles a scalar against a zero-length column", "`ifelse()` with an all-NA test returns a logical vector", "Under `R CMD check`, tests run from a temp dir against the INSTALLED package", "A `pkg::` call in a test passes `devtools::test()` and fails `R CMD check` if `pkg` is undeclared", "`sort()` and `order()` collate by `LC_COLLATE`", "testthat counts an uncaught error under `error`, not `failed`" (7 read). The rest were read by index line only (127 not read).
- code-check-shell.md: index only, since the diff has no shell code (about 120 headings not read).
- code-check-spatial.md: index only, since the diff has no spatial code (about 140 headings not read).

## Probes

All probes ran in a detached worktree of HEAD (af39a84), which was removed afterwards. The checkout was not touched apart from this file.

- **Branch test files.** test-store-pages.R (14 blocks), test-store-check.R (6), test-zotero.R (51), test-store-update.R (44) and test-store-build.R (23), run under `NOT_CRAN=true` `testthat::test_file()`. Counted as `failed > 0 | error`: 0 failed, 0 skipped.
- **Lint and test packages.** `lintr::lint()` on R/store.R and test-store-pages.R gives 0 lints. `tools:::.check_packages_used_in_tests(".", "tests/testthat")` is empty.
- **The bug restored.** The exact round-3 `.crd_page_starts` was pulled from `git show db073a5:R/store.R` and run on the new test's fixture. Old code: `1 NA 554 1194`. Page 3's true start is 353, so the old start is far past the test's `true3 + 40` bound. The range for a passage at the top of page 3 is `page 1, page_end 2`, which leaves out page 3. New code: `1 NA NA 1194`. The new test therefore goes red on the defect it was written for.
- **Fuzz test of the bound itself.** I wrote a random generator of documents, each 3 to 12 pages:
  - Page types: normal pages with line lengths of 4 to 14 words, pages with a repeated running head, two-column pages with left lines of 2 to 7 words (interleaved in pdftools order, written column after column in the stored text), short pages of 1 to 7 words, and blank pages.
  - Damage: 12 % of pages dropped from the stored text entirely, and 10 % with their first 1 to 40 words dropped.
  - Assertions:
    - (a) Every located start lies inside its own page's stored words, with at most 30 of that page's words before it.
    - (b) For every stored word, `.crd_page_range()` includes its true page, unless the word is one of at most 30 words of its page that come before that page's located start.

  HEAD, 1,200 documents (seeds 1 to 3): 4,191 of 8,937 pages located, **0 start violations, 0 range violations**. Against the round-3 code, seed 2 finds 1 start violation and 35 range violations (a word of page 5 read as pages 3 to 4). So the fuzzer can reach the defect, and HEAD does not have it.

## The mechanism, re-checked

Every place the code takes a quantity from one text or record and applies it to another.

| where a quantity from pdftools / the parent item is applied to the stored text / the attachment | code | verdict |
|---|---|---|
| start window "begins within the first 30 words" (pdftools order) | R/store.R:2132, `first <- seq_len(min(lead, m))` | only a search rule. Any position it yields is then bounded by the stored-text gap check. Holds |
| end window "ends within the last 30 words" (pdftools order), used as the previous page's located end | R/store.R:2133, 2149-2152 | `end_k[q]` is a unique match of page q's own words, so it lies in q's stored region. If a two-column page puts it early, the gap only grows, which is the conservative direction. Holds |
| walk-past allowance (round 3's finding) | R/store.R:2175, `while (q >= 1L && nw[q] < window) q <- q - 1L` | **gone.** The allowance is now `lead` stored words whatever was walked past (R/store.R:2178, `gap > lead`). A walked page whose words are in the stored text is counted inside the gap (conservative). A walked page the reader dropped adds nothing. Fuzz test above: 0 violations |
| short-page test `nw[q] < window` (pdftools word count) | R/store.R:2171, 2175 | decides only which page's end to measure from. If pdftools reads a page short but the reader holds many words for it, those words fall inside the gap and the next page goes NA. If pdftools reads a page long but the reader dropped it, `end_k[q]` is NA and the next page goes NA. Both conservative. Holds |
| exact starts summed from pdftools pages, each normalised on its own | R/store.R:2106-2110 | applied only after `identical(paste(norm, collapse = "\n\n"), doc)`. On a mismatch the pages are located instead. Holds |
| stringr code-point positions in `doc` compared with ragnar chunk `start`/`end` | R/store.R:2154 `d$at`; 1617-1620 | `doc <- as.character(md)` is the text `markdown_chunk(md)` indexes (R/store.R:1975, 1988). Both are 1-based code points (research/store-pages.md). Holds |
| page record keyed by `.crd_origin_id(pages$origin)`, joined to hits by `.crd_origin_id(origin)` | R/store.R:2555, 1420 | one function, and the same ingest path on both sides. Holds |
| `crd_store_check()` `changed` taken from the parent's `version` / `dateModified` | R/store.R:3410-3416 | the claim is about the item only ("the item was edited", R/store.R:3301-3302). The attachment is checked only for being live under the same item and library (R/store.R:3376-3404), and `attachment_gone` says exactly that. Holds |
| update: a kept document keeps the recorded version per (origin_id, item_key, library); attachment key from the current source | R/store.R:3128-3141 | origin_id carries the attachment directory, so a kept document's attachment key cannot differ from the recorded one. A new parent is taken as it is now, as the comment says. Holds |
| crd_search `citation_key` (the attachment directory's parent, now) beside `item_key` (the parent as recorded) | R/store.R:1623-1625 | two different facts, each documented as what it is (R/store.R:1527-1535). Holds |

No transfer of a quantity from one artifact to another remains that the code applies without checking it against the artifact it is about.

## Findings

None. Clean.

## Enumeration of claims (terminating table)

Rows S, Z, N, C, R, ZS and T are round 3's rows, each re-verified at HEAD. `git diff db073a5 HEAD` changes only `.crd_page_starts()` (its roxygen, comment and loop), the `.crd_items_cols` comment, one research paragraph and test-store-pages.R. It does not touch man/, NEWS.md, CLAUDE.md, R/zotero.R or data-raw/. So every row whose code lies outside those hunks is re-read at its line and carries round 3's evidence. The tests behind it pass at HEAD (probes above). Rows marked **new** cover sentences added or changed by af39a84.

### R/store.R

| # | claim (paraphrased) | verdict at HEAD |
|---|---|---|
| S1 | `.crd_search_items`: `NA` where no record; distinct values joined by `/` | holds: R/store.R:1396, 1399-1402; test "a search joins a file's two items with /" |
| S2 | `.crd_search_pages`: `NA` where no pages for the document | holds: R/store.R:1417-1421 (loop over `intersect`) |
| S3 | crd_search `item_key`, `library` doc (recorded parent key, `"user"` or groupID; NA for a pre-#53 store until rebuilt; `/`; check says whether still there) | holds: R/store.R:1527-1535; `.crd_items_of`; tests "a search names the item and library", "an older store with no item record still searches" |
| S4a | `page`/`page_end` are the PDF's own page counted from 1 | holds: `seq_along(st)` in prepare (R/store.R:1983) |
| S4b | located pages around a passage give its pages; an unlocated one widens the range | holds: `.crd_page_range` (R/store.R:2219-2235); fuzz test (b) |
| S4c | "A page counts as located only where the stored text reaches its start within 30 words of the previous page's end" (R/store.R:1541-1542, man/crd_search.Rd:69-70) | **holds now** (was false). `gap > lead` with no allowance (R/store.R:2178). Where the previous page is too short to anchor, the gap is measured from the last page that can anchor, and the short page's stored words count inside the 30, so the stated bound holds and is stricter. Fuzz test (a): 0 violations |
| S4d | the few words between read as the earlier page | holds: range [lo, p-1]; tests "a page located past its running head ...", new "a short page whose text the reader dropped ..." |
| S4e | `NA` for a non-PDF and for a pre-#56 store until rebuilt | holds: R/store.R:1980; `.crd_pages_read` NULL (R/store.R:2528) |
| S5 | `.crd_zot_collection_pdfs` @return carries the identity columns | holds: R/store.R:1824-1829 |
| S6 | prepare `pages`: read for starts, written to `pages-*.tsv`, fallback reader | holds: R/store.R:1963-1986 |
| S7 | pages written before any return; unembedded still ingested; non-PDF writes none; failure costs pages only | holds: R/store.R:1977-1986 precede `markdown_chunk` (R/store.R:1988); tests "prepare writes pages when the embedding service fails", "writes none for a file with no pages" |
| S8 | `.crd_page_starts`: a `window`-word run beginning within the first `lead` words, unique | holds: R/store.R:2132, 2122 |
| S9 | out of order dropped by the longest increasing run | holds: R/store.R:2181-2201; test "pages read out of order keep only the increasing run" |
| S10 | roxygen (**new wording**, R/store.R:2075-2083): "a start more than `lead` stored words after them is dropped; a page too short to anchor is walked past to the page before it, with no more words allowed" | holds: R/store.R:2175-2178 |
| S11 | first page starts at 1; "the first page is never NA" | holds: R/store.R:2117; the LIS cannot drop it (no start is below 1, and ties go to the earliest index) |
| S12 | exact: normalised, summed, checked, located on mismatch | holds: R/store.R:2105-2111; test "the pdftools text gets exact starts" |
| S13 | runs in a mirai worker; base R, `stringr::`, `ragnar::` only | holds: body; `environment(page_starts) <- baseenv()` (R/store.R:1931); test "the page functions are self-contained" |
| S14 | stringr a tenth of a second vs 30 s | developer's measurement; not re-run (R/store.R:2112-2113) |
| S15 | earliest unique start window; latest unique end window | holds: R/store.R:2145-2152 |
| S16 | comment (**new wording**, R/store.R:2160-2170): "checked against the stored text, it cannot [sit a column into it] ... The allowance stays `lead` stored words whatever was walked past" | holds: the bound is 30 stored words without exception (S4c). A left column of 30 words or fewer could still be read as the earlier page, but that falls inside the documented 30-word allowance (repo convention: accepted). Not a column beyond it |
| S17 | comment: "A page too short to anchor ... is walked past to the page before it" (**new**) | holds: R/store.R:2175; test "a page too short to anchor, such as a figure, does not cost the next its start" (fixture: a 2-word figure page, gap inside 30) |
| S18 | `.crd_page_range`: last located start ≤ `start` through the page before the first located start > `end`; exact when every page around is located | holds: R/store.R:2226-2235; test "a passage's page range" |
| S19 | `.crd_ingest_pages` returns `origin`, `page`, `start` (NA unlocated), parsed from the right | holds: R/store.R:2268-2275 |
| S20 | `.crd_store_ingest` `pages` for ingested documents only | holds (unchanged code); test-store-build passes |
| S21 | `.crd_items_cols` comment (**new wording**): "as its table is created" | holds: the DDL at R/store.R:2477 is built from it. Round 3's single-source-of-truth wording is gone; the four hand re-typings agree (accepted) |
| S22 | `.crd_items_read`: by origin id, one row per item for a linked file | holds: R/store.R:2452-2456, 2505 |
| S23 | writes replace the whole record, refuse a repeated row and a missing origin | holds: R/store.R:2471-2480, 2537-2546; test "the item record refuses a repeated item and a row with no origin" |
| S24 | `.crd_pages_read`: one row per page, NULL start for unlocated | holds: R/store.R:2527-2530 |
| S25 | build warning: no item record means no item named and every document not recorded | holds: R/store.R:2873-2878; test "a store with no item record reads as not recorded throughout" |
| S26 | build warning: no page record means no page | holds: R/store.R:2881-2884; S2 |
| S27 | update "What it records" (R/store.R:2921-2928) | holds: `new_items()` (R/store.R:3128-3141); `kept_pages` from `old_pages` only (R/store.R:3239); tests "an update keeps a kept document's version", "a store built before item records gets them" |
| S28 | update comment: a parent the record lacks is taken now and counted | holds: R/store.R:3122-3140 |
| S29 | pages of every kept document as recorded, and of each newly read one | holds: R/store.R:3237-3240; replaced documents are in `dropped`, so no (origin_id, page) collides |
| S30 | a version moved on a kept document alone does not rewrite the store | holds: `same_items(kept_items)` (R/store.R:3155-3157); the test asserts "Store is current" |
| S31 | crd_store_check: read-only, Zotero read as crd_zot_src_lookup reads it, DBI and duckdb only | holds: R/store.R:3330-3334, 3359; no ragnar call |
| S32 | one row per document and item, in `origin` order | holds: R/store.R:3356 (radix) |
| S33 | `citation_key` now, NA where none or not found | holds: R/store.R:3420 |
| S34 | versions and modified times then and now (UTC; modified moves with an unsynced edit) | holds per research/zotero-sqlite.md (not re-run) |
| S35 | seven statuses and their meanings | holds: R/store.R:3410-3416; test "each document's item is checked against Zotero now" reaches all seven |
| S36 | (library, key) finds one item or none | holds: Zotero's `UNIQUE (libraryID, key)`; R/store.R:3378-3381 |
| S37 | every column built at full length | holds: R/store.R:3346-3354 |
| S38 | build and update return `citation_key`, `src_path` only | holds: R/store.R:3151 (`current()`), and the build's return |

### R/zotero.R (unchanged since round 3)

| # | claim | verdict |
|---|---|---|
| Z1 | crd_zot_snapshot: crd_store_check takes a snapshot when the log has commits | holds: crd_store_check calls `.crd_zot_connect` (R/store.R:3359) |
| Z2 | `.crd_zot_library_name`: `"user"`, a groupID as text, NA for a feed | holds (R/zotero.R:351) |
| Z3 | `.crd_zot_identity`: key and library are the identity; version and dateModified as documented | holds (R/zotero.R:373-390); test "a store source carries its parent's key, library, version and attachment" |
| Z4 | #45 snapshot claims | carried from #68 |

### NEWS.md (unchanged since round 3)

| # | claim | verdict |
|---|---|---|
| N1 | items kept and checked; statuses named | holds (S3, S27, S35) |
| N2 | "A page counts as located only where its start follows the previous page's end within 30 words of the stored text" | **holds now** (S4c) |
| N3 | 82.4 % across 25 sampled PDFs | consistent: 734 / 891. Re-run after af39a84 gave identical numbers, which fits a fix that can only drop pages, where no sampled page sat in the dropped band |
| N4 | four columns at the stated positions; pre-release store NA and not recorded until rebuilt; update records items of kept documents but no pages | holds: R/store.R:1622-1636; S27 |

### CLAUDE.md repo section (unchanged since round 3)

| # | claim | verdict |
|---|---|---|
| C1 | architecture and test-tree lines | holds |
| C2 | snapshot bullet | carried from #68 |
| C3 | identity bullet | holds (S27, S35) |
| C4 | 8-word window within the first 30 words, unique; longest increasing run; NA where not located | holds (S8, S9) |
| C5 | "a PDF read with pdftools gets exact starts" | holds in practice (S12; located on a mismatch, the safe direction) |
| C6 | "A start is kept only where the stored text reaches it within 30 words of the previous page's located end" | **holds now** (S4c). It does not mention the walk, but the walk can only make the bound stricter |
| C7 | 82.4 % of 891; a pre-#56 store gives none until rebuilt | consistent |

### research/store-pages.md, research/README.md

| # | claim | verdict |
|---|---|---|
| R1 | offsets are 1-based code points; no form feed; MarkdownDocument normalisation | consistent with the code (mechanism table) |
| R2 | how a page is located; the running head never anchors alone | holds (S8; test "a repeated running head does not anchor a page") |
| R3 | two-column account (**new sentence**): "walked past to the page before it, with no more words allowed: an allowance counted from pdftools' text let a page's own words through where the reader had dropped the short page (code-check round 3)" | holds: R/store.R:2175-2178. The historical half is reproduced above (round-3 code gives 554 against a true 353) |
| R4 | "The only words a search can put on the wrong page are the few between ... (at most 30 ...)" | **holds now**: fuzz test (b), 0 range violations at HEAD; 35 against round-3 code |
| R5 | 891 / 734 / 82.4 %; median 82.7 %; 36.4 % of 11, 37.5 % of 8; 790 (88.7 %); 56 dropped | consistent: 4/11, 3/8, 790/891, 790 − 734 = 56 |
| R6 | books 89.3 / 62.6 / 60.9 % (92.1 / 86.0 / 65.4 before) | consistent; not re-runnable |
| R7 | hand check: last words 4 to 18 words before the start | consistent with a gap of 30 or less |
| R8 | real store: 43 of 66 (65 %), nine hits inside range, four `ok` | consistent (43/66 = 65.2 %) |
| R9 | 0.23 s for 355 pages; pdftools read as well as the reader | the second holds (prepare body) |
| R10 | README row "82.4 % of 891 pages" | consistent |
| R11 | header "Verified: 2026-11-29", produced by `data-raw/measure_page_starts.R` | holds: the script `pkgload::load_all()`s the source tree (data-raw/measure_page_starts.R:13), so the re-run measured HEAD's code |

### research/zotero-sqlite.md

| # | claim | verdict |
|---|---|---|
| ZS1 | WAL section | carried from #68 |
| ZS2 | `items.version` sync counter, `synced = 0` count, UTC dateModified, identity is key + library, itemID machine-local | developer's measurement; consistent with `.crd_zot_identity` |

### Tests, helpers, data-raw

| # | claim (test name or comment) | verdict |
|---|---|---|
| T1 | test-store-pages: each page found; running head; head words on the page before; past the lead or never appear is NA (including "Page 4 cannot be checked against page 3's end"); too-short page; out of order (comment "Pages 2 and 5 follow page 4's text and page 3's ... page 3 follows page 2's"); range; self-contained | hold: all pass at HEAD. In the out-of-order comment, gaps computed from the fixture are 60 words (page 2), negative (page 4), 0 (page 3), and more than 30 (page 5) |
| T2 | "a two-column page is never placed a column late" | holds (passes) |
| T3 | "the pdftools text gets exact starts": round 3's vacuous comment and assertion | **removed** by af39a84; the remaining assertions hold |
| T3n | **new** test "a short page whose text the reader dropped allows the next page no extra words" and its comment ("page 3 ... its first unique window sits a column in. Allowing page 2's six words would keep it") | holds and discriminates. The fixture's page-3 left column is 35 words, which is more than 30 and at most 36. Round-3 code keeps the start at 554 (true 353) and the range `1-2` excludes page 3, so both assertions fail. HEAD gives NA and range `1-3`, so both pass |
| T4 | prepare tests (pages to their own file; none for a non-PDF; written when embedding fails) | hold |
| T5 | test-store-check: all six | hold |
| T6 | test-store-update item and page tests | hold |
| T7 | test-zotero identity tests | hold |
| T8 | helper-store `.crd_test_sources`, `.crd_test_pages` base R only | hold |
| T9 | helper-zotero comment on fixed `version` / `modified` | holds |
| T10 | make_toy_zotero fixed dateModified, version 0 | holds; the toy schema check in test-zotero.R passes |
| T11 | measure_page_starts.R reads as the build does and prints by sample index | holds (data-raw/measure_page_starts.R:13, 34) |

### Newly true or false because of round 3's fix

| # | effect | verdict |
|---|---|---|
| X1 | the fix tightens the gap check, so pages that were located may now be NA (a short page with words in the stored text plus the trailing words around it now counts against 30) | conservative direction. No sentence claims a short page is free. The test name in S17 is true of its fixture (a 2-word page). The research numbers re-ran identical, which is consistent |
| X2 | `nw[q]` (pdftools words) no longer adds to any stored-text quantity | holds: `nw` is read only in the `while` condition (R/store.R:2175) |
| X3 | no copy of the old "its words allowed for" wording remains | holds: a grep of R/, man/, NEWS.md, CLAUDE.md, research/ and tests/ finds none |

index, diff and changed files read from file
