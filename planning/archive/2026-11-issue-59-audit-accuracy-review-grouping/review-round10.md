## Checklist read

- code-check.md, read in full: the `## Mechanisms` intro, the H3 prose of "A proxy is not the property" and the H3 prose of "Zero-length, empty, and unset are three different things". Read in part: "A guard that fails toward pass" (opening paragraphs only). The other 35 of the file's 38 H3s were not read in full.
- code-check-r.md: one heading read in full, "`vapply(..., USE.NAMES = FALSE)` strips ALL dimnames, row names included". It is adjacent to finding 3 but does not cover it. These shapes were checked against the index lines only: `%in%` over `.row`; `which.max` ties; `order()` on numeric and integer keys (no collation involved); `duplicated()`. 133 headings were not read.

index, diff and changed files read from file.

## Method

- I made two worktrees under the scratchpad, `rv10/br` at f601ba6 and `rv10/main` at a450e53, and removed both afterwards.
- I copied the round 9 harness to `rv10/h` and added `r10_*` scenarios. Each was written with main's `crd_aud_write()`, which gives migrate mode, and each `_cg` variant adds `claim_group`, standing for an audit the branch wrote. Each scenario was updated on main and on the branch. I re-ran r9_fb_order, r9_fb_usedbest and r9_fb_orphan on f601ba6.
- `.token_score(old, tokens(new))` is the share of the **new** row's tokens found in the old text. I computed scores directly from it.

## Enumeration

| new row's best old row | old row's proposers | audit | scenario | f601ba6 result | property |
|---|---|---|---|---|---|
| free | one (its owner, edited) | migrate / cg | one_fuzzy (r9), r10_fair (T2) | owner carries it | (a) |
| free | several; the owner scores highest | migrate | r9_fb_order, r10_fair | owner wins; the new sentence gets nothing | (a) |
| free | **several; a new short sentence whose words are a subset of the old text outscores the owner, which was edited by adding words** | migrate | **r10_short, r10_short_rev** (XC 1.0 vs XA2 0.786) | **XC takes X's `yes`, notes and quote; owner XA2 left NA; no warning, because X counts as used** | **fails**: in the other direction X's tokens are 11/11 in XA2 and 6/11 in XC; origin/main gives both |
| free | the same | cg | **r10_short_cg** | the same | **fails** |
| free | several; the loser's other old row has no descendant | migrate | r10_loser | XA2 loses X (the defect above); T is named "not carried" | X fails; T (b) |
| free | the same | cg | r10_loser_cg | T dropped silently | X fails; T (c), as main |
| used by an exact join | one | migrate / cg | r10_exactbest(_cg) | XC gets nothing; T2 gets T | (a) |
| used by the migration | several | migrate | r9_fb_usedbest | QN gets nothing; T2 gets T's `no` | (a) |
| **an unreviewed row (not `has_manual`) used by an exact join**, next best a reviewed row | several | migrate / cg | **r10_unrev2(_cg)** | **CB skips its best (Y, unreviewed) and takes X's `yes` from X's owner XB3 (0.636 vs 0.615); XB3 left NA; no warning** | **fails**; origin/main gives both |
| an unreviewed row, deleted | one | migrate | r10_unrev2_nb, r10_unrev_del | CB takes X's `yes` | as main (main also gives it) |
| free, an orphaned line row of a joined paragraph whose lines all changed | one (the joined row cannot propose) | migrate | r9_fb_orphan | QO takes L3's `no`, as main; J left unreviewed with the conflict warning | as round 9 |
| any reviewed row with an NA paraphrase, `min_similarity <= 0` | — | any | rv10/z | `crd_aud_upd()` errors before writing | finding 3 |

The rest is clean:
- ties go to document order;
- `used`, `n_fuzzy` and `.old_group` are correct, and one old row goes to one new row, so `claim_group` is not shared;
- the "not carried" warning runs after the fallback;
- `min_similarity = 1` skips the block.

## Findings

- **[severity: bug]** R/audit.R:335-343. The arbitration between proposers compares scores that are not comparable across new rows.
  - **The defect.** `.token_score(old, tokens(new))` is normalised by the proposing row's own token count. A short new sentence whose words are a subset of the old text therefore scores 1.0. Meanwhile the old row's real owner, edited by adding words (a method, a crew, a place), scores lower. The fix uses this score to decide "goes to the one it fits best", so the shorter proposer wins.
  - **Measured on f601ba6** (`r10_short`, `r10_short_rev`, `r10_short_cg`). Old row X `yes`: "…documented in Tributary Creek at 12 sites during the 2019 surveys". v2 has the owner XA2 (the same sentence plus "snorkel … by provincial crews") and a new sentence XC "…documented in Tributary Creek". XC takes X's `yes`, notes and quote, and XA2 is left NA.
  - **No warning in either mode.** X counts as used, so migrate mode does not name it either. origin/main gives the review to both rows.
  - **Why it matters.** This is round 9's defect, a protected review moved off its owner onto another claim and the owner silently unreviewed, reached through the new tie-break. Measured the other way, X's tokens are 11/11 in XA2 and 6/11 in XC, so the old row fits the owner better, and the property's second clause fails.
  - **Options:**
    - arbitrate with a symmetric measure, such as shared tokens over the union of both rows' tokens, or the minimum of the two directions;
    - when more than one row proposes for one old row, give it to none and name it (a warning outside migrate mode too);
    - give it to all, as main does.
  - **Rule:** code-check.md, "A proxy is not the property"

- **[severity: bug]** R/audit.R:226 and 321-323. The candidate pool is `has_manual`, so the fall-through to a next-best row survives whenever the best old row is an unreviewed one.
  - **The defect.** The fix's rule is "takes nothing when its best is already taken", and it is applied only among reviewed rows. An unreviewed old row with the same key is never scored. That row may be exact-joined to its unchanged sentence, or still unverified from the last update. A new row whose real best is that row falls through to the reviewed row behind it, competes for it, and can beat its owner (the defect above).
  - **Measured** (`r10_unrev2`, `r10_unrev2_cg`). Y is unreviewed and unchanged. CB scores 0.82 on Y and 0.64 on X `yes`. CB takes X's `yes`, notes and quote from X's edited owner XB3 (0.615), which is left NA, with no warning. origin/main gives both.
  - **Fix.** Score against every old row of the section and key, and take nothing when the best has no manual work or is used.
  - **Rule:** code-check.md, "A proxy is not the property"

- **[severity: fragile]** R/audit.R:337. A score taken from a named vector puts its name into the row names of `want`.
  - **The defect.** `scores` is named by `existing$paraphrase[cand]` through `vapply`'s `USE.NAMES`, and `data.frame(score = scores[best])` takes that name as a row name. When a reviewed old row's paraphrase is NA and it is the best at score 0, the row name is NA.
  - **Reaching it.** That needs `min_similarity <= 0`, which nothing refuses. `crd_aud_upd()` then errors "row names contain missing values" before writing (reproduced, rv10/z). origin/main runs.
  - **Fix.** `score = unname(scores[best])`, or `USE.NAMES = FALSE`.
  - **Rule:** none
