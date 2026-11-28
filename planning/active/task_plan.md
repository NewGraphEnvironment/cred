# Task: Backlog move 2: audit accuracy and review grouping (#36, #9, #21, #18) (#59)

**If we do it:** an `auto` row on hard-wrapped Rmd means the passage bears on the claim, a `no_match` row says whether the abstract at least fits, and a claim with several citations is reviewed once, in a review app that reloads its CSV. **If we never do:** `auto` rows keep reading as verified when they aren't, and multi-citation claims are reviewed N times.

## Context

Move 2 of `planning/backlog.md`: two batches, one phase per batch, one PR. Move 1 (#58), which it
waited on, merged in PR #62 (v0.10.0). The four members were all FREE on 2026-11-28.

- **#36:** `crd_cit_ext_rmd()` reads line by line, so on hard-wrapped Rmd the "sentence" is a line
  fragment. `crd_aud_verify_all()` then files unrelated passages as `auto`.
- **#9:** `crd_aud_verify_abstract()` touches only `NA` rows. A `no_match` row never learns whether
  its abstract at least fits the claim.
- **#21:** rows that share one multi-citation claim have no group, so the same claim is reviewed N
  times.
- **#18:** the review app reads its CSV once. A `verify_all`/`score` run in another session is
  invisible, and the app's Save then overwrites that run.

## Decided at the gate (owner, 2026-11-28)

- **#36: no new `verified` status.** Unwrap paragraphs and keep `min_score = 0.2`. Weak `auto` matches
  stay visible through `crd_aud_score()`'s existing `prose_weak`/`prose_very_weak` flags.
- **#9: new `abstract_check` column** (`ok` / `fail` / `no_abstract`, `NA` = not checked), written on
  `no_match` rows only. `verified` is never changed. `crd_aud_score()` reads it:
  `no_match_abstract_ok` scores 2, `no_match_abstract_fail` scores 1, and unchecked stays
  `no_match_found` at 1.
- **#21: Tiers 1 and 2 in this PR.** A `claim_group` column, plus the app showing, sorting and heading
  by group. Tier 3 (two-panel grouped view, batch "mark all", group risk flags) is filed as its own
  issue naming move 2.
- **claim_group IDs are stable:** `crd_aud_upd()` keeps each group's existing ID and gives a new group
  max + 1.
- Mechanism, decided here:
  - `crd_aud_verify_abstract(check_no_match = TRUE)` is on by default. It is additive: it writes only
    the new column.
  - A group is keyed by `(section, paraphrase)`.
  - The app's default order is each group's first `row_id`, so groups stay adjacent and in document
    order whatever their IDs.
  - `claim_group` sits after `section` in `.audit_col_order`, and `abstract_check` after
    `review_flag`.
  - #18 is a Reload button plus a "changed on disk" notice (polling the file's mtime). Reload with
    unsaved edits, and Save onto a file changed since load, both ask first in a modal.

## Phase 1: Batch 5a: unwrap paragraphs (#36)

- [x] Before building: `bash "$T/skills/_shared/members_check.sh" <origin> 59 59-backlog-move-2-audit-accuracy-and-review --batch 5` (T from `soul_published_tree`). If it exits non-zero or prints any line but `FREE`, build nothing in this batch: write the line under `## Open decisions` and stop.
- [x] Failing tests in `tests/testthat/test-rmd.R`:
  - a hard-wrapped paragraph returns the whole sentence for each key, including a key on the
    paragraph's second line (#36's fragment case);
  - headings, list items, table rows and blockquotes are not joined to their neighbours;
  - code chunks still split paragraphs;
  - `line_num` is the line the key sits on.
- [x] `R/rmd.R`: an internal `.rmd_paragraphs(lines)`. It joins consecutive non-blank lines after
  `crd_chnk_strip()`. A blank line, a horizontal rule or `:::` ends a block. A heading, a table
  row or `:::` is a block of its own. A list item, a numbered item or a blockquote's first line
  starts a new block, and a blockquote's lines join without their `>` markers. A leading YAML
  block is skipped. `crd_cit_ext_rmd()` hands each paragraph to `crd_sent_ext_key()`. (Revised
  after the plan review, G3/G12.)
- [x] `R/sentence.R`: docs say the input is a paragraph of prose, not a line. Add a test in
  `test-sentence.R` for a multi-sentence paragraph.
- [x] **Migration guard (written data outlives the fix):** after the upgrade, an existing CSV built
  from wrapped Rmd holds line-fragment paraphrases. `crd_aud_upd()`'s fuzzy fallback scores only the
  share of *new* tokens found in the *old* paraphrase, so a whole sentence measured against its old
  fragment can fall under 0.4. Human reviews would then be dropped with the row.
  - Failing test in `test-audit.R`: a `verified = "yes"` row whose paraphrase is the old fragment
    survives `crd_aud_upd()` on the same Rmd once unwrapped.
  - Fix, as revised (plan review G1/B1): extraction also computes the paraphrase the old
    line-by-line code wrote (`crd_sent_ext_key()` of the key's line), and `crd_aud_upd()`
    exact-joins on it. A row matched this way carries a human verdict with its quote, notes
    and `claim_type`. A machine verdict is cleared so `crd_aud_verify_all()` matches the whole
    sentence. The two-direction score was dropped: in reverse, a short old paraphrase matches
    any sentence that holds its few words.
  - Check that the existing "completely different text" and `min_similarity` tests still hold.

## Phase 2: Batch 5b: abstract check on no_match rows (#9)

- [x] Failing tests:
  - `test-score.R`: `.score_row()` with `abstract_check` gives `ok` → 2 / `no_match_abstract_ok`,
    `fail` → 1 / `no_match_abstract_fail`, and `NA` or `no_abstract` → 1 / `no_match_found`;
    `crd_aud_score()` passes the column through and works when it is absent.
  - `test-audit.R`, against the toy Zotero DB (`inst/extdata/zotero.sqlite`):
    - `crd_aud_verify_abstract()` writes `abstract_check` on `no_match` rows and leaves `verified`,
      `quote` and `page_or_section` as they were;
    - `check_no_match = FALSE` reproduces the old behaviour;
    - human-reviewed rows are never touched;
    - `crd_aud_upd()` keeps `abstract_check`.
- [x] `R/audit.R`:
  - `crd_aud_verify_abstract()` gains `check_no_match = TRUE`. It re-checks a row that already has a
    value only under `overwrite_verified`. An unresolved key is left `NA`.
  - `.score_row()` gains `abstract_check`; `crd_aud_score()` passes it.
  - `abstract_check` joins `.audit_col_order` and `crd_aud_upd()`'s `manual_cols`.
- [x] Repair the split roxygen block. `crd_aud_eval_inline`'s title is currently verify_abstract's
  first line, and `crd_aud_verify_abstract`'s title starts mid-sentence ("queries the local Zotero
  database ..."). Then `devtools::document()`.

## Phase 3: Batch 6a: claim_group (#21, Tiers 1-2)

- [x] Before building: `bash "$T/skills/_shared/members_check.sh" <origin> 59 59-backlog-move-2-audit-accuracy-and-review --batch 6`, same rule as Phase 1.
- [x] Failing tests in `test-audit.R`:
  - `crd_aud_write()` gives the rows of one `[@a; @b; @c]` sentence one `claim_group` and a
    single-citation sentence its own;
  - the same sentence in two sections forms two groups;
  - IDs are integers in document order on a fresh write;
  - `crd_aud_upd()`, after a sentence is inserted earlier, keeps every existing group's ID and gives
    the new group max + 1;
  - a group whose paraphrase was fuzzily matched keeps its ID, and all rows of one fresh group share
    one ID;
  - a CSV written before this column existed gets IDs on its first update.
- [x] `R/audit.R`:
  - `crd_aud_write()` assigns `claim_group` by `(section, paraphrase)` in document order.
  - `crd_aud_upd()` builds the stable mapping: each fresh group takes the existing ID its matched
    rows carry, unless another fresh group already took it; otherwise max + 1.
  - Add the column to `.audit_col_order`.
- [x] `R/review.R` (Tier 2 visibility):
  - `claim_group` column in the table;
  - default order by each group's first `row_id`;
  - detail panel headed "Group N, k citations" when k > 1;
  - `columnDefs` keyed by column name, not position, so adding a column cannot misassign widths.

## Phase 4: Batch 6b: reload the CSV (#18)

- [x] Move the server out of `crd_aud_review()` into an internal `.crd_aud_review_server(audit_file)`
  so it can be tested. The launch function is otherwise unchanged.
- [x] Failing tests in a new `tests/testthat/test-review.R`, using `shiny::testServer()` and skipping
  when shiny/DT are absent:
  - Reload picks up a CSV rewritten on disk;
  - Reload with unsaved edits asks first and keeps them on cancel;
  - the changed-on-disk flag rises after an external write;
  - Save onto a changed file asks first instead of overwriting;
  - grouped order and the claim_group header from Phase 3.
- [x] `R/review.R`:
  - Reload button in the top bar;
  - `shiny::reactivePoll()` on the file's mtime drives the notice;
  - modals for reload-with-unsaved and save-over-changed;
  - the load time is recorded at each load and save.

## Plan review fixes (review-plan.md)

- [x] B1: a migrated row keeps human verdicts only; machine verdict, quote and candidates cleared
- [x] G1: old-style paraphrase exact join replaces word-for-word containment
- [x] G2: fuzzy pass skips exact matches and uses each existing row once
- [x] G3/G12: blockquotes joined without markers; leading YAML skipped
- [x] G5: `crd_aud_verify_abstract()` clears the score of each row it changes
- [x] G11: wrapped equals unwrapped; two sentences in one paragraph; two-line blockquote
- [x] G4: merge test for `claim_group`
- [x] G8/AC1/S1/S2: detail panel lists the group's sources with verdicts (abstract check on
  `no_match`); `abstract_match` in the edit dropdown
- [x] `test-matching.R`'s fixture separates its claims into paragraphs (consecutive lines are
  one paragraph now)

## Phase 5: Docs, follow-up issue, release notes

- [ ] File a follow-up issue for review G9: reload and re-apply unsaved edits, so Save over a
  changed file has a lossless choice.
- [ ] File the Tier 3 issue: the grouped view, batch actions and group risk flags, with #21's mockup
  and the gate decisions, naming move 2 (#59). Name it only in the `**Verified:**` paragraph or
  move 2's state cell of `planning/backlog.md`.
- [ ] `CLAUDE.md`:
  - the taxonomy section gains `abstract_check` and `claim_group`;
  - the Architecture line for `audit.R`/`review.R`;
  - the Open Issues list (drop #9, #18 and #21; add the Tier 3 issue).
- [ ] Vignette `vignettes/citation-audit.Rmd`: fix the sentences this makes false (step 4's "For
  remaining NA rows", the status table) and show `abstract_check` on the Pacific Salmon Treaty
  `no_match` row. Its own rewrite is batch 9.
- [ ] `NEWS.md` bullets under the development heading, and `Bump: minor` in the PR body.

## Validation


- [ ] Tests pass (`devtools::test()`, with errors grepped)
- [ ] `lintr::lint_package()`: no new lints against `origin/main`
- [ ] `devtools::check()`: 0 errors, 0 warnings (CI fails on a warning since #38)
- [ ] `pkgdown::check_pkgdown()` (no new export expected)
- [ ] `/code-check branch` clean
- [ ] PWF checkboxes match landed work
- [ ] `/planning-archive` on completion

**How each change is proved:**

- #36: the wrapped-paragraph test, and the vignette re-rendered with its chapter text hard-wrapped
  by hand. The PDF match must still land on the right passage.
- Each new test is first run red against the unfixed code, including the migration guard.
- #9: on the toy DB, the vignette's Treaty row shows `abstract_check = "fail"`, and `doe2021`
  still becomes `abstract_match`.
- #18: `testServer`, plus one manual launch: edit the CSV from another R session and watch the
  notice appear.
