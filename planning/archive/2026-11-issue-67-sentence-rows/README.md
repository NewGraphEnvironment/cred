## Outcome

Backlog move 5 carried batch 11 alone (#65); batch 12 (#63, #64) was split off at the plan gate.
The audit now has one row per sentence and key: `crd_cit_ext_rmd()` splits each paragraph by
`crd_sent_ext_key()`'s own rules (lifted into `.sent_frags()`, `.sent_cites()`,
`.sent_informative()`), and a sentence too short to stand alone still falls back to its
paragraph. `crd_aud_upd()` gained a split step between the exact join and the line upgrade: a
sentence whose older text (a 0.11 to 0.13 joined paragraph, or a pre-0.11 line holding two citing
sentences) is exactly an old row's takes it as an ancestor, inheriting a `yes` with its quote and
page only, and notes and claim type always; any other human verdict is named. Building it showed
the plan's two lists of older texts had to overlap (`.legacy` keeps shared lines, so an edited
shared line blocks the line upgrade). The branch review then ran six rounds, five of them each
finding a defect inside the previous round's fix, all in the similarity match's guess at which
claim a paragraph row or joined row makes; the owner chose to remove the guess (decision 6):
similarity now matches only single claims, a short sentence never inherits by it, and a review on
a multi-claim row that no join took is always named. What was learned: when every fix is a better
proxy for a property the data cannot state, the review loop does not converge, and the remedy is
to stop carrying across that boundary and name instead. `findings.md` holds the plan corrections,
the 29-row restore-the-bug table and each round's mechanism.

## Measurement

- Rows: two downstream audits went 263 to 273 and 96 to 108 rows per sentence (10 and 12 rows held
  two sentences; no single-sentence row's paraphrase changed). Run on temp copies with the
  branch, 18 and 14 rows were split from rows holding several sentences; 7 of 8 and 10 of 11 human
  verdicts land where `main` puts them, and the other one in each is named (one `corrected`
  contested or on a multi-claim row; one `corrected` on a two-sentence row, per gate decision 2,
  whose `yes` sibling went to both sentences).
- `main` against the branch over 96 update scenarios: the control key cited once gives identical
  rows in all 96; differences are confined to the two-sentence key, as decided.
- The single-claim test is sound over 45 rows that three writer generations produce for 12
  paragraph shapes: 0 of the 20 rows classified single cover more than one claim, all 18 rows
  covering more are refused, and 7 one-claim rows are refused conservatively (a sentence citing
  its key twice, a short-only paragraph, a pre-0.11 line piece). This turned "a joined row always
  cites twice" from an assumption into a measurement.
- Tests: 1370 passing before, 2399 after (`devtools::test()`, 2 skips both times); 142
  similarity compositions in two table-driven tests.

Wrong turns kept: round 1 to 5's fixes (best fit over non-wider rows; containment as wideness;
fell-back rows contesting by best fit, then by their own sentence; claims by citing fragment; a
paragraph-scored short sentence) each closed one shape and opened another; all are in
`findings.md` and the round files.

## Evidence

The comparison and enumeration scripts ran from the session scratchpad and are not kept; their
numbers are above and in `findings.md`, and the two enumerations they grew into are committed in
`tests/testthat/test-audit.R`.

Closed by: the pull request for branch 67-backlog-move-5-sentence-rows-and-grouped
