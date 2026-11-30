# Code-check round 7 (#61): prose claims in README.Rmd and vignettes/audit-trail.Rmd

## Checklist read

Diff read from file (`diff7`). Code read: `R/audit.R` (`.audit_col_order`, `.reorder_cols()` and every
`write_csv()` call site; `crd_aud_upd()` roxygen; the split warning near line 317; the
pre-0.11 conflicts warning near line 420; the fuzzy pass's `single`, `still_cited` and `reached`; the
final `lost` warning near lines 529-538); `R/review.R:186` (the app writes `dat()`, which keeps the file's
column order); `R/rmd.R` (paragraph lines joined with a space, so `paraphrase` holds no line break);
the repo's `CLAUDE.md` bullet on `crd_aud_upd()`; and testthat fixtures in `tests/testthat/test-audit.R`.
One probe ran in a detached worktree, since removed.

## Findings

- **[severity: bug]** README.Rmd:134 and vignettes/audit-trail.Rmd:161: "one whose sentence was deleted, or
  rewritten past resemblance, is dropped without a warning" (the vignette ends "...without one"). The code
  names such reviews in some cases. `crd_aud_upd()`'s final warning names every unplaced human review where
  `migrate | existing$.row %in% reached | (!single & still_cited)` holds (R/audit.R:533-534). Resemblance is
  only the `reached` term. Three cases name a review whose sentence was deleted:
  1. **A current audit, with a row holding more than one claim, while its key is still cited in the
     section.** That means a sentence citing the key twice, or a sentence too short to stand alone, whose row
     falls back to its paragraph. I reproduced it. The audit is written from "Smith [@smith2019] found coho
     rear in side channels, as later work agreed [@smith2019]." plus a second sentence citing the same key,
     and both rows are marked `yes`. Delete the first sentence and run `crd_aud_upd()`, and it warns
     `Reviews not carried to any row of the updated audit; review these again: a: smith2019 (yes)`. Neither
     sentence resembles the other.
  2. **An audit written before 0.11.0 (no `claim_group` column), on its first update.** `migrate` names every
     unplaced review, including one whose text is gone. The `CLAUDE.md` bullet says so: "(always, on an
     older audit's first update)".
  3. **A claim with no words to score (`See [@key].`).** It is added to `reached` whenever any unmatched new
     row shares its section and key (R/audit.R:465), whatever that row says.

  For case 2 the sentence is wrong, not just incomplete. It promises silence where the code warns, and the
  same holds for cases 1 and 3, which arise on audits current cred writes. The error points the safe way:
  the user gets more warnings than promised, never fewer. The roxygen at R/audit.R:122-127 states the rule
  by the code's definition: "named ... when an edited sentence resembled it but could not take it, or when
  its row held more than one claim and its key is still cited in the section". Possible fixes: say "is
  usually dropped without a warning", or add the multi-claim condition and the older-audit case.
  - **Rule:** writing.md "State each claim by the code's definition"

## Checked and holding

- **vignettes/audit-trail.Rmd:115, a row spans several lines where a quote or a note holds a line break.**
  This holds. `paraphrase` is space-joined. `candidate_quotes` is JSON from `jsonlite::toJSON()`, which
  escapes newlines. `quote` (PDF passages) and `notes` (free text) can hold raw newlines, which
  `readr::write_csv()` writes inside quotes.
- **:138, section, key and verdict are written first, on the first line.** This holds. `.audit_col_order` is
  section, claim_group, citation_key, verified, notes, and so on. Every package writer calls
  `.reorder_cols()` before `write_csv()`. The review app and the vignette's own manual write keep the order
  read from the file. Sections, keys and verdicts hold no newline, so a verdict change always rewrites a
  line that contains the key, and `-G <key>` lists the commit. A row's `paraphrase` also carries
  `[@key]`, so a co-cited row of another key matches too. That only adds commits to the list, and the
  claim is about completeness.
- **:145, a change to only a quote or the candidate passages can sit on a later line.** This holds, and it is
  stated with "can". A note with a line break also pushes later columns, and the note's own later lines,
  off the first line. The sentence does not claim its list is exhaustive.
- **:147, `-S` lists only the commits where the key's count changed, which are the commits that added or
  removed its rows.** This holds closely enough. The count changes when a row is added or removed (key
  plus paraphrase), or in rare edge cases, such as a note naming the key. A verdict-only commit leaves the
  count unchanged.
- **:147, `git blame` names the commit that last changed each line.** Correct.
