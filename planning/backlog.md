# cred backlog: move order: move order

**Verified:** 2026-11-27 against 18 open issues · **Produced by:** a read of every unbatched open
issue body (`gh issue list --state open`) and its comments (none had any) · each older premise
checked against `origin/main` at 6b1874b (all 18 still hold: none disproved, none done) · open work
in downstream repos searched (`repo:<owner>/<repo> is:open cred`): a downstream corpus repo has open
issues waiting on #45 and on #53 · move 2 split #63, #64 and #65 off as new work, placed by the next sweep

**Verified:** 2026-11-29 against 12 open issues · **Produced by:** a read of the three issues no
batch placed (#63, #64 and #65, each split from move 2 and filed after it was planned; none had
comments) · their premises checked against `origin/main` after move 2's merge (`55da75e`): one
row per (paragraph, key) and no grouped view or edit re-apply, so all three hold · open work in
downstream repos searched (`org:NewGraphEnvironment is:open crd_aud_review OR claim_group OR
crd_aud_upd`): a downstream report repo has an open issue running cred's citation audit, which a
change to row shape reaches

How to use this file: `/backlog-sweep` writes it. Take the first move in **Moves** that is not
ticked and not **waiting**; `/planning-init <umbrella>` plans it, one phase per batch, one PR.
A move that waits only on other moves is `open`, with them in `waits on`; `**waiting**` is for
a blocker outside this file (the owner, another repo, a PR, a count).
When the plan finds that a batch, or one of its members, is more than one PR's work, it carries the first piece and files each other piece as its own issue, naming the move it was split from, and places it nowhere in this file. The split may be recorded by number only in a `**Verified:**` paragraph, the move's state cell, its batch's carry line or an `## Order` table's `gate` cell, which `backlog_moves.sh unplaced` reads as provenance: the next `/backlog-sweep` reads the issue as unplaced, and folds it into a move other than the one it was split from.
`/gh-pr-merge` step 9c ticks the move on merge, and opens a move `**waiting** on PR #N` (this
repo's PR, and no other condition) when that PR merges; `/compact-prep` names the next, skipping a
move whose `waits on` names a move not yet ticked. A plan that defers one of its batches sets that
section's first line to `- [ ] Not yet in a move`: the tick leaves it open and says so, and `next`
names it once the move is done, for the next pass to place. A `NONE` from
`backlog_moves.sh next` that names batch sections means those batches have no move yet, and a
plain `NONE` is not the end either while an open issue is named nowhere here (`/compact-prep`
counts them): run `/backlog-sweep` again, the backlog is not finished.

**Verified:** 2026-11-29 against 11 open issues · **Produced by:** a read of the two open issues the file placed nowhere (#71, #72) and their comments, and `backlog_moves.sh lanes` over a draft · batch 12 is left in move 5 here: its PR, still open, sets that batch to not yet in a move, and the pass after that merge places it

**Verified:** 2026-12-01 against 6 open issues · **Produced by:** a read of the two open issues the file placed nowhere (#73, #74, both filed during move 4) and the singles' bodies, `backlog_moves.sh lanes` over a draft, and a search of the org's open work on the audit (a downstream report repo has an open issue running cred's citation audit, which a change to citation extraction reaches) · batch 12, deferred by move 5, gets move 6 · #72 leaves the singles for batch 13, since #73's cross-reference keys are one of the shapes its measurement covers

## Moves

| move | umbrella | batches | state | lane | waits on | model |
|---|---|---|---|---|---|---|
| - [x] 1 | #58 | 1, 2, 3, 4: check clean, ingest reporting, push manifest, search fallback (7 issues) | done: https://github.com/NewGraphEnvironment/cred/pull/62 | A | — | sonnet |
| - [x] 2 | #59 | 5, 6: audit match accuracy, review app grouping (4 issues) | done: https://github.com/NewGraphEnvironment/cred/pull/66 | B | 1 | opus |
| - [x] 3 | #60 | 7, 8: store document identity and page, WAL-safe Zotero read (3 issues) | done: https://github.com/NewGraphEnvironment/cred/pull/69 | A | 1 | fable then opus |
| - [x] 4 | #61 | 9, 10: docs, pre-commit hook (4 issues) | done: https://github.com/NewGraphEnvironment/cred/pull/75 | B | 2, 3, 5 | sonnet |
| - [x] 5 | #67 | 11, 12: sentence rows, grouped review (3 issues) | done: https://github.com/NewGraphEnvironment/cred/pull/70 | C | — | fable then opus |
| - [x] 6 | #76 | 12: grouped review (2 issues) | done: https://github.com/NewGraphEnvironment/cred/pull/79 | A | — | fable then opus |
| - [x] 7 | #77 | 13, 14: citation extraction, store connect doc (3 issues) | done: https://github.com/NewGraphEnvironment/cred/pull/80 | B | 6 | opus |

Tracks are separate efforts, not moves: none in this repo.

## Order

| # | tracking | batch | issues | gate | headless | why here |
|---|---|---|---:|---|---|---|
| 1 | #58 | Check clean: #32, #38 | 2 | none: `Imports: tibble`, `Suggests: openxlsx`, ASCII strings, then drop `error-on` | likely | one `R CMD check` run verifies all three warnings, and `error-on` goes only once all are cleared |
| 2 | #58 | Ingest reporting on ragnar 0.4.0: #51, #49 | 2 | measure whether 0.4.0's progress message handles the file names that got it turned off | — | both live in `.crd_store_ingest()`, tested against one ragnar 0.4.0 ingest |
| 3 | #58 | Push manifest output: #54, #26 | 2 | the dry run prints this store's entry by default, the full manifest behind an argument | — | both change what `crd_store_push()` writes or prints, one test file |
| 4 | #58 | Search fallback: #47 | 1 | option 1, 2 or 3 of the issue (changes a public default) | — | a small change to `crd_search()`, in the store-side PR |
| 5 | #59 | Audit match accuracy: #36, #9 | 2 | a new `weak` status and/or new `review_flag` values, stored in every audit CSV | — | both change what an automated verdict means, and meet in `crd_aud_score()` |
| 6 | #59 | Review app grouping: #21, #18 | 2 | the `claim_group` column (stored in the CSV) and which tiers are in scope | — | one review-app module; grouping also flows through `crd_aud_write`, `crd_aud_upd`, `crd_aud_score` |
| 7 | #60 | Store document identity and page: #53, #56 | 2 | the new per-document tables or columns (stored data); measure first whether the markdown reader's text aligns with pdftools' pages | — | both add a record per document at ingest, so one rebuild of every store pays for both |
| 8 | #60 | WAL-safe Zotero read: #45 | 1 | export a guarded-copy reader, or only document quitting Zotero before a build | — | the Zotero read layer batch 7 extends |
| 9 | #61 | Docs: #34, #17, #71 | 3 | none | likely | one pkgdown build and one review copy; the vignette describes the app as batch 6 leaves it, and #71 rewrites the README opening #34 also rewrites |
| 10 | #61 | Pre-commit hook: #3 | 1 | the default audit CSV path; block only on newly staged `no_match` rows | — | blocks on the statuses batch 5 may redefine |
| 11 | #67 | Sentence rows: #65 | 1 | one row per (sentence, key), which rewrites every multi-sentence paraphrase stored in an audit; how `crd_aud_upd()` carries reviews from the joined rows, and whether `claim_group` keys on the sentence | — | changes the row shape batch 12 groups, and a downstream report's audit with it |
| 12 | #76 | Grouped review: #63, #64 | 2 | the group risk flag's column and values (stored data); the grouped view's layout; what keys an unsaved edit for re-apply | — | one review-app module and one test file, built on the claim groups batch 11 settles |
| 13 | #77 | Citation extraction: #72, #73 | 2 | whether extraction moves to pandoc's AST or the regex narrows, decided from #72's measurement; which Quarto cross-reference prefixes are skipped | — | one measurement on real chapters is the oracle for both, and both change which keys `.cit_ext_rmd()` and `.sent_cites()` read |
| 14 | #77 | Store connect doc: #74 | 1 | — | likely | a one-sentence roxygen fix riding with batch 13's PR |

### 1. Check clean

- [x] Carried by move 1, #58 (merged in https://github.com/NewGraphEnvironment/cred/pull/62)

**Touches:** `DESCRIPTION`, `R/store.R`, `R/audit.R`, `.github/workflows/R-CMD-check.yaml`

#32 and #38 describe the same three warnings; #38 adds removing `error-on` once they are cleared.
`Imports: tibble` (`crd_search()` and the audit functions return tibbles), `Suggests: openxlsx`
(a guarded optional path in `crd_aud_fmt_xlsx()`), and the em dashes in string literals in
`R/store.R` and `R/audit.R` replaced by ASCII.

### 2. Ingest reporting on ragnar 0.4.0

- [x] Carried by move 1, #58 (merged in https://github.com/NewGraphEnvironment/cred/pull/62)

**Touches:** `R/store.R`, `tests/testthat/test-store-build.R`, `CLAUDE.md`

#51 reads ragnar 0.4.0's `ingest_summary` for each failed document's reason, keeping the
`documents` table as the record of what was ingested. #49 turns ragnar's per-file progress back
on for builds and updates if 0.4.0 prints file names safely, or records what still fails.

### 3. Push manifest output

- [x] Carried by move 1, #58 (merged in https://github.com/NewGraphEnvironment/cred/pull/62)

**Touches:** `R/store.R`, `tests/testthat/test-store-push.R`

#54: the dry run prints only the pushed store's entry and the list of store names, so a logged
dry run carries no other store's provenance. #26: a `notes` field written when given and
preserved by the merge when not.

### 4. Search fallback

- [x] Carried by move 1, #58 (merged in https://github.com/NewGraphEnvironment/cred/pull/62)

**Touches:** `R/store.R`, `tests/testthat/test-store.R`

#47: a degraded hybrid search warns only once per reason and store, so later degraded calls
return BM25 rows silently. The gate picks one of the issue's three options.

### 5. Audit match accuracy

- [x] Carried by move 2, #59 (merged in https://github.com/NewGraphEnvironment/cred/pull/66)

**Touches:** `R/rmd.R`, `R/sentence.R`, `R/audit.R`, `tests/testthat/test-rmd.R`, `tests/testthat/test-sentence.R`, `tests/testthat/test-score.R`

#36: on hard-wrapped Rmd, `crd_cit_ext_rmd()` returns the line, not the sentence, so `auto` rows
match unrelated passages; unwrap paragraphs before splitting sentences, and consider a stricter
`min_score` or a `weak` status. #9: check `no_match` rows against the abstract too, as a
`review_flag` that `crd_aud_score()` reads.

### 6. Review app grouping

- [x] Carried by move 2, #59 (merged in https://github.com/NewGraphEnvironment/cred/pull/66)

**Touches:** `R/review.R`, `R/audit.R`, `tests/testthat/test-audit.R`

#21: a `claim_group` for rows sharing a paraphrase, kept through `crd_aud_upd()`, sorted together
in the app, with later tiers for a grouped view and group risk flags. #18: the app reloads its
CSV when another session rewrites it.

### 7. Store document identity and page

- [x] Carried by move 3, #60 (merged in https://github.com/NewGraphEnvironment/cred/pull/69)

**Touches:** `R/store.R`, `R/zotero.R`, `tests/testthat/test-store-build.R`, `tests/testthat/test-store-update.R`, `tests/testthat/test-zotero.R`

#53: record each document's parent item key, library and item version at ingest, a resolve
check, and the parent key and library in `crd_search()`. #56: record where each PDF page starts
in the stored text, so `crd_search()` returns `page` and `page_end`. A downstream corpus repo
waits on #53 to re-key its stores.

### 8. WAL-safe Zotero read

- [x] Carried by move 3, #60 (merged in https://github.com/NewGraphEnvironment/cred/pull/69)

**Touches:** `R/zotero.R`, `tests/testthat/test-zotero.R`

#45: Zotero 10 keeps its database in WAL mode, and the `immutable=1` read misses commits not yet
checkpointed, so a build soon after a sync can use an older library. A downstream corpus repo
waits on the fix.

### 9. Docs

- [x] Carried by move 4, #61 (merged in https://github.com/NewGraphEnvironment/cred/pull/75)

**Touches:** `README.Rmd`, `README.md`, `DESCRIPTION`, `vignettes/citation-audit.Rmd`, a new `vignettes/audit-trail.Rmd`

#34: the README describes corpus search beside the audit, and drops the shipped roadmap item.
#17: an audit-trail vignette on the CSV-as-state, git-as-history workflow.
#71: describe cred by what it checks rather than by bookdown and `@citekey`, in the vignette
opening, the README tagline and opening, `DESCRIPTION`'s Title and Description, and the GitHub
About text, together. It rewrites the same README opening as #34, so the two land in one edit.

### 10. Pre-commit hook

- [x] Carried by move 4, #61 (merged in https://github.com/NewGraphEnvironment/cred/pull/75)

**Touches:** `inst/hooks/`, `R/hook.R`, `tests/testthat/test-hook.R`

#3: `crd_hook_install()` and a hook template that runs `crd_aud_upd()` on commit and blocks only
when newly staged rows are `no_match`.

### 11. Sentence rows

- [x] Carried by move 5, #67 (merged in https://github.com/NewGraphEnvironment/cred/pull/70)

**Touches:** `R/rmd.R`, `R/sentence.R`, `R/audit.R`, `tests/testthat/test-rmd.R`, `tests/testthat/test-sentence.R`, `tests/testthat/test-audit.R`

#65: a key cited in two sentences of one paragraph is one row holding both, so the second claim is
verified only if the passage found for the pair supports it. One row per (sentence, key) changes
every such stored paraphrase, so the gate decides how an update carries the joined rows' reviews
(move 2's upgrade path is the precedent, and its review record the warning) and whether
`claim_group` keys on the sentence, which also stops a co-cited claim splitting into two groups.

### 12. Grouped review

- [x] Carried by move 6, #76 (merged in https://github.com/NewGraphEnvironment/cred/pull/79)

**Touches:** `R/review.R`, `R/audit.R`, `tests/testthat/test-review.R`, `tests/testthat/test-score.R`, `vignettes/citation-audit.Rmd`

#63: #21's Tier 3, a two-panel grouped view (one row per claim group, a card per source), batch
"mark all" actions, a group risk flag from `crd_aud_score()` (all matched, mixed, none matched)
and a filter by group. #64: Save over a CSV changed on disk keeps both the other session's
results and the reviewer's unsaved edits, re-applied by row identity rather than `row_id`.

### 13. Citation extraction

- [x] Carried by move 7, #77 (merged in https://github.com/NewGraphEnvironment/cred/pull/80)

**Touches:** `R/rmd.R`, `R/sentence.R`, `R/audit.R`, `tests/testthat/test-rmd.R`, `tests/testthat/test-sentence.R`, `README.Rmd`, `vignettes/citation-audit.Rmd`, a new `research/citation-extraction.md`

#72: run the audit's citation regex and pandoc's `Cite` elements (`pandoc --to json`) over the chapters of two real reports, diff them, and decide from the diff whether extraction narrows its regex or moves to pandoc's AST. #73: Quarto cross-references (`@sec-x`, `@fig-x`) read as citation keys, and `.chapter_order()` assuming `.Rmd`; its fix is one of the shapes that decision covers, after which Quarto is documented as supported. A change here changes which rows a downstream report's audit holds.

### 14. Store connect doc

- [x] Carried by move 7, #77 (merged in https://github.com/NewGraphEnvironment/cred/pull/80)

**Touches:** `R/store.R`, `man/crd_store_connect.Rd`

#74: `?crd_store_connect` still says pushing a store is out of scope, which `crd_store_push()` contradicts; replace the sentence with a pointer to it and grep the docs for other copies.

## Singles

- #2: pre-draft passage retrieval. Move 3 gave `crd_search()` a page range for each passage, one of its open asks; docx sources in the store and a formatter for drafting prompts are still open. Re-scope it or close it on the owner's word (model: opus).

## Closed and transferred

- none in this pass.
