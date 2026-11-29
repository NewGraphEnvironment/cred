## Outcome

Backlog move 2 carried four issues in one PR.

- **#36:** `crd_cit_ext_rmd()` joins each paragraph's lines, read as pandoc reads blocks, before
  taking a key's sentence. Hard-wrapped Rmd now gives whole sentences.
- **#9:** `crd_aud_verify_abstract()` checks `no_match` rows against the Zotero abstract, writing a
  new `abstract_check` column that `crd_aud_score()` reads.
- **#21, Tiers 1 and 2:** a `claim_group` column, stable across `crd_aud_upd()`, and a review
  app that keeps a claim's rows together and lists its sources side by side.
- **#18:** the review app notices a CSV rewritten on disk, reloads it, and guards Save.

Three follow-ups were filed for the next sweep to place: #63 (#21's Tier 3), #64 (reload and
re-apply edits) and #65 (one row per sentence).

Most of the work was in `crd_aud_upd()`.

- **The upgrade problem:** once paragraphs are joined, an audit written line by line has to keep
  its reviews.
- **The fuzzy problem:** the update's fuzzy match has to stop moving a review onto another claim.
  On `origin/main` it took part even for unreviewed rows that matched exactly, which is the
  plan review's G2, a pre-existing defect.
- **What it cost:** thirteen review rounds, eight of them finding a defect inside the previous fix.
- **What ended it:** cutting back rather than adding rules.
  - The one-time upgrade matches lines by exact text only.
  - The fuzzy fallback gives each row its best old row or nothing, never ranking competing rows.
    Each score is a row's share of its own tokens, so scores are not comparable across rows.
  - Every human review or note the update cannot place is named in a warning.

## Measurement

- **Behaviour checked against `origin/main`:** scenario harnesses of 25, 5, 34, 51 and 15 cases
  were each run on `origin/main` (a450e53) and the branch. After each fix, only the targeted
  scenarios changed, always toward a warned or unreviewed outcome, never toward a wrong verdict.
- **The terminal enumeration, round 12:** 197 old rows holding a person's work were traced to end
  states, with these counts: 108 carried, 29 absorbed into a warned row, 19 contested and named,
  39 named as not carried, and 10 dropped where the sentence is gone. Nothing ended anywhere else.
- **The cost of the upgrade's safety:** a wrapped paragraph edited before upgrading comes back
  unreviewed, with its old reviews named. `origin/main` would have fuzzy-carried them, sometimes
  onto the wrong claim.
- **Final validation at 6e29002:**
  - 1227 tests pass, 2 skipped.
  - `R CMD check` gives 0 errors and 0 warnings. Its 3 notes predate the branch.
  - 0 lints; `check_pkgdown` is clean.

## Evidence

- `review-round*.md`, `review-plan.md` and `review-verdict.md` in this directory.
- The harness scripts were scratch files and were not committed. Each round file describes its
  scenarios.

Closed by: the PR from branch `59-backlog-move-2-audit-accuracy-and-review`
