# Task: Backlog move 6: grouped review (#63, #64) (#76)

**If we do it:** a sentence citing several sources is reviewed as one claim: one row per claim group with a card per source, batch "mark all" actions, a group risk flag in `crd_aud_score()`, and a reviewer's unsaved edits re-applied when the CSV changed on disk. **If we never do:** multi-citation claims stay three serial rows, and a reload still discards unsaved edits.

## Context

A sentence citing several sources is one claim (`claim_group`, one row per sentence and key since #65). Today the review app lists such a claim as several separate rows. The detail panel shows the claim's other sources, but nothing marks a claim whose sources disagree, and each verdict is set one row at a time. Separately, when another session rewrites the CSV, Save offers only Overwrite (losing that session's results) or Reload (losing the reviewer's edits).

This move does both in one PR on branch `76-backlog-move-6-grouped-review-63-64`, as Batch 12 of `planning/backlog.md`:
- #63: a grouped view of claims with a card per source, batch "mark all", a stored `group_flag`, and a filter by claim group.
- #64: "Reload and re-apply my edits".

## Decided at the gate

- **Already settled, by the owner on 2026-11-29 at #67's gate (recorded in #63 and #64):**
  - `group_flag` is written by `crd_aud_score()`.
  - Its values are `all_matched`, `mixed` and `none_matched`, on every row of a claim citing two or more sources, and blank on a single-source claim.
  - A row counts as matched when `verified` is `auto`, `abstract_match`, `yes` or `corrected`.
  - A row counts as not matched when `verified` is `no_match`, `no` or `NA`.
  - A `context` row is left out of the count.
  - An unsaved edit is keyed by `(section, citation_key, paraphrase)`.
- **Owner, 2026-12-01, at this gate:**
  - **Layout:** a "By row / By claim" switch. By row is today's table, unchanged apart from the new claim filter. By claim shows the claim list on the left and the selected claim's source cards on the right. Both views use the same filters; a claim is listed when any of its rows passes them.
  - **Flag on save:** when the CSV already has a `group_flag` column, Save recomputes it for every claim with the helper `crd_aud_score()` uses. A CSV without the column is saved without one. The app always shows the live flag.
- **Mechanism, decided in the plan:**
  - One helper, `.group_flag(group, verified)` in `R/audit.R`, serves the score, the app's display and Save.
  - `crd_aud_score()` recomputes `group_flag` on every run, whatever `overwrite` says. The flag follows from the claim's verdicts, not from one row's score. The file is written when the flag changed, even if no row needed scoring (today that case returns early with "No rows to score.").
  - Claims are counted by `claim_group`. An audit without that column (written before 0.11.0) is counted by `.claim_group_ids(section, paraphrase)`, and no `claim_group` column is added.
  - A `verified` value outside the taxonomy is left out of the count, as `context` is. A claim citing two or more sources with nothing left to count gets a blank flag.
  - `group_flag` goes after `review_flag` in `.audit_col_order`.
  - `crd_aud_upd()` already drops it, as it drops `review_score`: only `manual_cols` are carried. So the only change there is one sentence in its documentation.
  - On a card, "Mark all" sets `verified` on every row of the claim, including rows the filters hide. Each card keeps its own verdict dropdown and notes, and **Update claim** applies them all. Card inputs are named by `row_id`.
  - Re-applying edits: an edit is applied where the row's value on disk still equals the value the reviewer started from, or where it is now a machine verdict (`auto`, `abstract_match`, `no_match`, `NA`). Otherwise disk's value is kept and the edit is named as a conflict: a different human verdict, or different notes. An edit whose key matches no row, or more than one row (the same sentence twice in a section), is named and not applied. After a re-apply the edits are still unsaved, so the reviewer saves.
  - The vignette's screenshots are not retaken: they already predate `claim_group`. A follow-up issue is filed for new ones that include the claim view.

## Phase 1: Group risk flag in `crd_aud_score()` (#63)

- [x] Before building: `bash "$T/skills/_shared/members_check.sh" <origin> 76 76-backlog-move-6-grouped-review-63-64 --batch 12` (T from `soul_published_tree`). On a non-zero exit, or any line but `FREE`, build nothing and write the line under `## Open decisions`.
- [x] Tests first in `tests/testthat/test-score.R`:
  - every value: all matched, mixed, none matched, blank on a single-source claim;
  - `context` left out (a claim of two whose other row is `context`);
  - `yes` and `corrected` count as matched, `no` as not;
  - an audit with no `claim_group` column;
  - the flag refreshed when `overwrite = FALSE` and every row is already scored (the file is rewritten);
  - the file left untouched when nothing changed (compare md5).
- [x] `.group_flag()` added in `R/audit.R`, beside `.claim_group_ids()`.
- [x] `crd_aud_score()` writes `group_flag`; the early return is restructured as described above.
- [x] `group_flag` added to `.audit_col_order`.
- [x] `crd_aud_score()`'s documentation explains the column and its values; `crd_aud_upd()`'s documentation says scores *and* the group flag are not carried.

## Phase 2: Grouped view, batch actions, claim filter (#63)

- [x] Tests first in `tests/testthat/test-review.R`:
  - pure helpers: `.review_claims(d, full)` gives one row per claim, with id, number of citations, preview and live flag, listing a claim when any of its rows passes the filter;
  - through `shiny::testServer()`:
    - the claim filter (`f_group`) shows one claim alone in both views;
    - "Mark all: yes" sets every row of the claim, including one the filter hides;
    - a per-card override followed by **Update claim** changes only that row;
    - Save recomputes `group_flag` when the column exists and does not add it when absent.
- [x] UI in `R/review.R`:
  - a `view` radio switch ("By row" / "By claim");
  - `f_group` added to the filter row;
  - in claim view, a left column holding a `DT` claim list (`claims_tbl`) and a right column holding the cards (`claim_detail`);
  - row view keeps `tbl` and `detail` as they are.
- [x] Cards: header with key and verdict label (`.review_verdict_label()`); score and page; top quote; other candidates folded (the existing toggle markup, pulled out into a helper that both the row detail and the cards use); a verdict dropdown and notes field per card.
- [x] Batch actions: a "Mark all" status dropdown with an Apply button, and **Update claim**. Both set `unsaved`.
- [x] `do_save()` recomputes `group_flag` through `.group_flag()` when the column is present.
- [x] The roxygen Workflow section of `crd_aud_review()` describes the claim view.

## Phase 3: Reload and re-apply unsaved edits (#64)

- [x] Tests first, through `testServer()`:
  - an edit re-applied after another session's `verify_all`-style rewrite that also renumbered `row_id`;
  - an edit whose sentence is gone is named, not applied;
  - a conflicting human verdict on disk is kept and named;
  - a key matching two rows is named;
  - after a re-apply the edit is still unsaved, and Save writes both the disk changes and the edit;
  - both entry points: the Reload modal and the Save modal.
- [x] An edit log in the server: a `reactiveVal` of `(section, citation_key, paraphrase, column, base, new, base_quote)`, written only through `set_cells` (Update row, Update claim, Mark all), and cleared on save and on reload. A cell is logged only when its value changes; a row edited twice keeps its first base, and an entry whose value returns to its base is dropped (plan review B1).
- [x] Re-apply rules after the plan review (B1, G2, G3): a verdict edit is applied over a machine verdict only when the edit is a human verdict; disk already equal to the edit is a silent no-op; a verdict edit whose row's `quote` changed on disk is a conflict ("the quote changed"); after a re-apply the log holds the applied edits, each base reset to the disk value it was applied over.
- [x] Tests set every card input of a claim and assert the log holds exactly the changed cells; "Update claim with nothing changed logs nothing" (B2). The rewrite tests are split (A1): machine-verdict branch, `crd_aud_upd`-style `row_id` renumbering, disk equal to the edit, quote changed.
- [x] A pure helper, `.review_reapply(disk, edits)`, returns the updated data and a frame of what was not applied, with the reason for each.
- [x] A third button, "Reload and re-apply my edits", in both modals. What was not applied is shown in a modal listing each one.
- [x] The roxygen text explains it.

## Phase 4: Docs and release notes

- [x] `vignettes/citation-audit.Rmd`:
  - the claim view, "Mark all", the claim filter and re-apply, in the Interactive review section;
  - `group_flag` in the pipeline table and the score paragraph;
  - the "Review scores are not carried" line also covers `group_flag`.
- [x] `NEWS.md` bullet under the development heading. `Bump: minor` goes in the PR body.
- [x] `CLAUDE.md` above the marker: `group_flag` beside `abstract_check` and `claim_group` in the taxonomy notes, `review.R`'s line in the architecture block, and #63 and #64 removed from Open Issues.
- [x] File the screenshots follow-up issue: #78.

## Validation

- [x] Tests pass (`devtools::test()`, error grep)
- [x] `lintr::lint_package()` clean, compared per file against `origin/main`
- [x] `devtools::document()`; `pkgdown::check_pkgdown()`
- [x] `devtools::check()` (vignette builds)
- [x] `/code-check` clean (once over the branch with `/code-check branch`, three-round floor) — four rounds, ended on an enumeration (review-verdict.md)
- [x] PWF checkboxes match landed work
- [x] `/planning-archive` on completion, then `/gh-pr-push` (body: `Closes #63`, `Closes #64`, `Closes #76`, `Bump: minor`)

How each change is proved:
- `group_flag` by `test-score.R` cases over every value and edge.
- The views and batch actions by `testServer()` driving the real server.
- Re-apply by `testServer()` with an external rewrite that renumbers `row_id`.
- A guard restored to its bug must turn each new test red (code-check's mutation step).
- Before the PR, a scripted manual launch of `crd_aud_review()` on a toy audit (plan review AC2): Mark all under the `auto` filter, confirm the cards stay on the claim; override one card and Update claim; rewrite the CSV from a terminal; Reload and re-apply, and read the conflict modal.
- Mutation checks (AC3): turning off the change guard in the edit log, and the human-verdict guard on the machine branch, must each turn a test red.

