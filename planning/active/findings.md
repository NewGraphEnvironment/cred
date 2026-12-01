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

## Errors Encountered

| Error | Resolution |
|-------|------------|
