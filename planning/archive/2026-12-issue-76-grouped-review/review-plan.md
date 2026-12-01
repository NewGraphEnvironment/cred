# Plan review for #76 (Plan agent, 2026-12-01, spawned after the baseline, returned mid-Phase 2)

Blockers raised: 3
Owner forks: 0

| # | Finding | Verdict |
|---|---|---|
| B1 | No-change writes (Update row writes both cells; Update claim every card) logged, and an edit back to base logged as base→base, let re-apply revert fresh machine output | Adopted for Phase 3: log a cell only when it changes, drop an entry that returns to its base, the machine-verdict branch only for a human verdict, disk equal to the new value a silent no-op |
| B2 | testServer leaves unset card inputs NULL, so a per-card test passes whether or not every card is written | Adopted: Phase 3 tests set every card of the claim and assert the log holds exactly the changed cells, plus an "Update claim with nothing changed logs nothing" test |
| B3 | Claim selected by index into a list that changes after Mark all | Already fixed in Phase 2 before the review landed (`sel_claim` reactiveVal, pre-selected on redraw); regression test added |
| G1 | `input$f_group` unguarded breaks the existing server tests | Disproved: read with a NULL guard; existing tests pass unchanged |
| G2 | `crd_aud_fill_src(overwrite_verified = TRUE)` gives an `auto` row a new quote with `verified` unchanged; a re-applied `yes` would confirm an unread passage | Confirmed (audit.R fill_src writes `quote` and keeps `auto`); adopted: a verdict edit records its base quote and becomes a conflict ("the quote changed") when disk's quote differs |
| G3 | The log after a re-apply unspecified | Adopted: after a re-apply the log holds the applied edits, each base reset to the disk value it was applied over |
| G4 | Audits with no `claim_group` | Adopted as built: the claim view says to run `crd_aud_upd()`, `f_group` offers only "all"; test added |
| G5 | `group_flag` stale between scoring runs (fill_src, verify_abstract) | Declined: `crd_aud_verify_abstract()` never changes `verified`, so the flag stays true; `fill_src` leaves `review_score` stale the same way today, and `crd_aud_score()`'s doc says the flag is written afresh on every run |
| G6 | Mark all's choices unlisted | Built as yes, no, corrected, context; logging of unchanged rows handled by B1 |
| O1 | One write path | Built in Phase 2 (`set_cells`) |
| O2 | Fix old tests before adding `f_group` | Moot (G1) |
| A1 | Split the renumbered-rewrite test | Adopted: machine-verdict branch, `crd_aud_upd`-style renumbering, disk equal to new value, quote changed: separate tests |
| A2 | Card inputs assume `row_id` | Declined: the claim view needs `claim_group`, which only `crd_aud_write()`/`crd_aud_upd()` write, and both write `row_id` |
| S1 | Could split #64 into its own PR | Declined: #76 asks for one PR, and Phase 2 needed no rework |
| AC1 | Save test needs a stale flag | Already so: stored `all_matched` on claim 3, marked `no`, asserts `none_matched` |
| AC2 | Scripted manual launch | Adopted in Validation |
| AC3 | Name the mutation checks | Adopted: the change guard and the human-verdict guard must each turn a test red |

## Files the plan names

R/audit.R
R/review.R
tests/testthat/test-score.R
tests/testthat/test-review.R
vignettes/citation-audit.Rmd
NEWS.md
CLAUDE.md
