# Findings — Backlog move 6: grouped review (#63, #64) (#76)

## Issue context

**If we do it:** a sentence citing several sources is reviewed as one claim: one row per claim group with a card per source, batch "mark all" actions, a group risk flag in `crd_aud_score()`, and a reviewer's unsaved edits re-applied when the CSV changed on disk. **If we never do:** multi-citation claims stay three serial rows, and a reload still discards unsaved edits.

Planned from `planning/backlog.md`. Run `/planning-init <this issue>`: one phase per batch, one PR. If the plan finds a batch, or one of its members, is more than one PR's work, it carries the first piece and files each other piece as its own issue naming move 6.

## Batch 12: Grouped review

Why here: one review-app module and one test file, built on the claim groups batch 11 settled. Touches: `R/review.R`, `R/audit.R`, `tests/testthat/test-review.R`, `tests/testthat/test-score.R`, `vignettes/citation-audit.Rmd`. Gate: the group risk flag's column and values (stored data); the grouped view's layout; what keys an unsaved edit for re-apply.

| issue | title |
|---|---|
| #63 | Grouped review of multi-citation claims: grouped view, batch actions, group risk flag |
| #64 | Review app: reload and re-apply unsaved edits when the CSV changed on disk |


## Code read at the gate (2026-12-01)

- `crd_aud_upd()` carries only `manual_cols` (quote, claim_type, page_or_section, verified, notes, candidate_quotes, abstract_check) plus `claim_group`; `review_score`, `review_flag` and so `group_flag` are dropped (R/audit.R ~211).
- `crd_aud_score()` returns early with "No rows to score." when every row is scored and `overwrite = FALSE` (R/audit.R ~1075): `group_flag` must be computed before that.
- `crd_aud_verify_abstract()` clears `review_score`/`review_flag` on rows it changes; it never changes `verified`, so `group_flag` is unaffected.
- Review app: server is `.crd_aud_review_server()`; group helpers `.review_sort`, `.review_group_rows`, `.review_group_label`; candidate toggle markup inline in `output$detail`.
- Vignette screenshots (`vignettes/review-app-*.png`) date from 2026-02-26, before `claim_group`.

## Plan review (2026-12-01)

Findings and verdicts are in `review-plan.md`. G2 was confirmed in code: `crd_aud_fill_src()` gives an `auto` row a new `quote` and keeps `auto`, so a verdict edit records the quote the reviewer read.

## Browser run (2026-12-01, headless Chrome through chromote, toy audit with claims of 3, 1 and 2 sources)

- Layout: the switch sits in the top bar; the claim list (claim, sources, flag, text) is on the left and the cards on the right.
- Mark all `yes` on claim 1: its header moved from `mixed` to `all_matched`, its row stayed selected (`tr.selected` = 1) and all three cards read `yes`.
- Status filter `auto`: claim 1 left the list (2, 3 listed) and its cards stayed open.
- Another process rewrote the CSV (a `no_match` on another claim, a new quote on a claim 1 source). The top bar said so, and Save offered Cancel / Reload and re-apply my edits / Overwrite.
- Re-apply put back two `yes` verdicts and listed the source whose quote changed ("the quote changed since you reviewed it"), keeping it `no_match`.
- A jQuery `.click()` on a DT row does not select it; the driver needed real mouse events (`Input.dispatchMouseEvent`).

## Errors Encountered

| Error | Resolution |
|-------|------------|
| headless driver: jQuery `.click()` on a DT row selected nothing | real mouse events through chromote `Input.dispatchMouseEvent` |
