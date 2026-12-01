## Outcome

Backlog move 6 (#76) built #63 and #64 in one PR.
- `crd_aud_score()` writes `group_flag` on each row of a sentence citing several sources: `all_matched`, `mixed` or `none_matched`.
  - The owner's matched set is `auto`, `abstract_match`, `yes` and `corrected`; `context` is left out of the count.
  - The flag is written afresh on every run, because it follows the claim's verdicts rather than any one row's score.
- The review app gained a **By claim** view (owner's choice at the gate: a switch, side by side): one row per claim, a card per source, **Mark all**, **Update claim**, and a **Claim** filter in both views. Save rewrites a stored `group_flag`.
- **Reload and re-apply my edits** (#64) keeps another session's run and puts the reviewer's unsaved verdicts and notes back, keyed by section, key and sentence.
  - It names any edit whose row is gone or doubled, whose cell someone else changed, or (for a verdict) whose quote changed under it.
  - The quote rule came from the plan review: `crd_aud_fill_src(overwrite_verified = TRUE)` can give an `auto` row a new passage.

What was learned: every defect review found in the Shiny app had one cause, the server's state assumed equal to what the browser shows and will submit. It failed in three ways:
- a redraw replaced text the reviewer had typed but not applied;
- a select could not hold a value outside its choices, so the browser sent the first choice, or a blank;
- one fact (a row's claim) was worked out in two places.

Round 2 found a defect inside round 1's fix: keeping a filter's value across a redraw also kept a value a reload had removed. Round 4 closed the loop with an enumeration of every input, input read and state writer in `R/review.R`. One redraw remains: an edit in one view redraws the other view's unapplied inputs. Every fix found would leave a stale dropdown that writes over the edit, so the help says to apply what you type before switching views. Screenshots are owed in #78.

## Measurement

- 2561 tests pass, 0 fail; no new lints against `origin/main`. R CMD check gives 0 errors, 0 warnings and 4 notes, all from before the branch.
- Mutation checks: turning off each guard below turns a test red.
  - the edit log's change guard
  - re-apply's human-verdict guard
  - selecting a claim by number
  - Mark all applying typed notes
  - the blank filter guard
  - the keep-choice fallback
  - the off-list verdict choice
  - the blank Mark all guard
- Headless Chrome on a toy audit with claims of 3, 1 and 2 sources:
  - Mark all kept the claim selected, and its cards open, after the `auto` filter dropped it from the list.
  - Re-apply listed the source whose quote had changed and put two `yes` verdicts back (`findings.md`).
- Code check took four rounds and ended on an enumeration (`review-verdict.md`), after one Plan review (`review-plan.md`).

Closed by: the pull request for branch 76-backlog-move-6-grouped-review-63-64
