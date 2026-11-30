# Code-check round 2, branch 67-backlog-move-5-sentence-rows-and-grouped (base origin/main a079673, HEAD ea942cf)

## Checklist read

- **code-check.md** (38 H3): read the prose of all 14 under `## Mechanisms` (tables skipped).
  Not read: the 24 under Rules that stand alone, Security, and Spreadsheets and PDFs (no tool or
  shape of theirs in this diff).
- **code-check-r.md** (134 H3): read 7 in full: "Read-back shape must match write-back shape";
  "Cross-function consistency for label/string normalization"; "`paste()` with a zero-length
  argument returns length ONE, not zero"; "`strsplit()` drops a trailing empty field, so a
  trailing separator vanishes"; "`match()` treats NA as a matchable VALUE, so two unknowns join
  to each other"; "`data.frame()` recycles a scalar against a zero-length column"; "A
  dot-prefixed column name can be swallowed by the verb's own formal". Index lines only for the
  rest. Not read: 127.
- **code-check-shell.md** (75 H3): read 0 (no shell in the diff). Not read: 75.
- **code-check-spatial.md** (99 H3): read 0 (no spatial code). Not read: 99.

## Findings

- **[severity: bug]** R/audit.R:462-469 (round 1's fix, `best <- cand[!wider][which.max(scores[!wider])]`)
  — the fix takes the best fit *among rows that do not cite the key more often*, so when the
  row an edited sentence really came from is "wider" (a 0.11-0.13 joined row, or the sentence's
  own old row that cited the key twice), the pass falls through to the next-best row: **another
  claim's review**. The header comment of this same block (R/audit.R:418-422) states that rule
  ("falling through to a next-best row would hand it another claim's review"), and the fix breaks
  it. The wider row is still wanted as blocked, but that does not stop the next-best row being
  taken. Neither `main` nor the pre-fix commit (8e96b98) does this. The roxygen for
  `min_similarity` (R/audit.R:165-172, man/crd_aud_upd.Rd) also still says "nothing when that
  row ... cites the key more often than the sentence does", which is no longer what the code
  does. Reproduced on worktree copies of HEAD, 8e96b98 and origin/main (section `intro`, key
  `kkkk1111`, `crd_aud_upd()` at its defaults):
  1. A 0.11-0.13 audit holds the joined row of `A [@k]. B [@k].` (`yes`, note "J note") and a row
     for C, `Beaver ponds store sediment from upstream tributaries over many years [@k].`
     (`no`, note "C note"). Since then C was deleted (or its citation changed to another key,
     which is the natural fix after a `no`), and B gained one word. **HEAD: the edited B takes
     C's `no` and C's note**, while the only warning names the joined row's `yes` as contested.
     Nothing tells the user that B now holds another sentence's verdict. 8e96b98: both rows are
     left unreviewed, and both reviews are named. main: the joined row carries its own `yes`.
  2. Steady state, in an audit this branch writes: S cites the key twice
     (`... sediment [@k] from upstream reaches for decades [@k].`, `yes`) and is edited to cite
     it once, while D, a deleted sentence of the same section and key, held `no`. **HEAD: S
     takes D's `no` and note**, and S's own `yes` is named as not carried. 8e96b98 names both.
     main carries S's own `yes`.
  So a review lands on a claim its reviewer did not judge, which is the costliest error this
  package names. Round 1's fixture had only the sentence's own row among the non-wider
  candidates, so it could not reach this. One possible direction, to be checked against the
  round-1 fixture and test 11b: fall through only when the wider row fits no better than the
  non-wider best (round 1's case is a tie, since the paragraph row holds B's text), or only to a
  non-wider row whose text the wider candidate holds (the sentence's own row inside its
  paragraph), and otherwise take nothing, as before the fix.
  - **Rule:** code-check.md "A proxy is not the property" ; code-check.md "A fixture that cannot reach the failure mode"

- **[severity: bug]** R/audit.R:465-467 — when every candidate is wider, `top` is 0, and
  `min_similarity <= 0` (the documented range is 0 to 1) makes `top >= min_similarity` true.
  `best` is then `cand[integer(0)]`, and `if (free[match(best, cand)])` stops with "argument is
  of length zero". So `crd_aud_upd(min_similarity = 0)` errors on the commonest first update
  this branch targets: an edited sentence whose only old row is a 0.11-0.13 joined row.
  Reproduced on HEAD; main and 8e96b98 complete. Nothing is written, so nothing is lost, but a
  documented argument value fails. Guarding the block on `any(!wider)` closes it.
  - **Rule:** code-check.md "Zero-length, empty, and unset are three different things"

Also checked, no finding: `.sent_frags()` positions (forward fixed search) with non-ASCII text,
under a UTF-8 locale and under `LC_ALL=C`; the sentence index from `findInterval()`;
`.collapse_claims()` on empty and duplicated keys; the split step's ancestor, piece and
`kept_whole` logic against decisions 2, 4 and 5 and the Phase 2 corrections; the line-upgrade
`joined` predicate and `mig_rows` exclusion; no hidden column leaking from `crd_aud_write()` or
`crd_aud_upd()`; `.riskiest_type()` keeping the old expression's behaviour; `reached` recorded
before the fell-back `next`, so a skipped sentence's resembled reviews are still named.

index, diff and changed files read from file
