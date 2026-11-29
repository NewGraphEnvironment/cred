## Checklist read

- code-check.md: I read the `## Mechanisms` intro, plus the H3 prose of "A proxy is not the property" (the first five paragraphs) and "A guard's scope, escape hatches, and remedies" (the first six paragraphs). For "A guard that fails toward pass" I checked the index line only. The file has 38 H3s; 36 were not read in full.
- code-check-r.md: I read three headings in full, chosen because this code has their shapes. None applies.
  - "`match()` treats NA as a matchable VALUE, so two unknowns join to each other": `%in%` over `.row` and `used`, which never hold NA.
  - "`data.frame()` recycles a scalar against a zero-length column": `data.frame(i, row)`, where both are length 1.
  - "`vapply(..., USE.NAMES = FALSE)` strips ALL dimnames, row names included": the result is a scalar numeric with no dimnames, and nothing is indexed by name.
- 131 of 134 headings in code-check-r.md were not read.

index, diff and changed files read from file.

## Method

- I made two worktrees under the scratchpad: `rv11/br` at 11f7bd9 and `rv11/main` at a450e53. Both were removed afterwards.
- The harness is `rv11/h`. It reuses the round 10 `step.R` and `show.R`, and its `scen.R` sources rv10's definitions. It holds 15 scenarios, each run twice:
  - plain, written by main's `crd_aud_write()`, which gives migrate mode;
  - `_cg`, the same with `claim_group` added, which stands for an audit this branch wrote.
- The 15 scenarios: the r9 and r10 fallback cases, plus five new ones:
  - `r11_merge`: an unreviewed sentence and a reviewed one merged into one sentence;
  - `r11_notes_auto` and `r11_notes_na`: a contested row holding notes with a machine verdict, or with none;
  - `r11_three`: three rows propose the same old row.
- Every scenario was updated on main and on the branch. The results are in `rv11/h/out.txt`.
- `rv11/z/z.R` updates an audit whose `quote` column is missing. It errors on main as well as on the branch, so it is not a finding.

## Enumeration

| proposing row's best old row | proposers of the reviewed row | audit | scenario | 11f7bd9 result | property |
|---|---|---|---|---|---|
| free and reviewed | one (its edited owner) | migrate / cg | r10_fair(_cg) | XS carries X's `yes`; XC gets nothing; T2 keeps `no` | (a) |
| free and reviewed | several (owner plus a short new sentence, either order) | migrate / cg | r10_short, r10_short_rev (_cg) | both NA; X named in the contested warning; not repeated in "not carried" | (b) |
| free and reviewed | several (owner plus a new sentence before it) | migrate / cg | r9_fb_order(_cg) | both NA; T named as contested | (b) |
| free and reviewed | three | migrate / cg | r11_three(_cg) | all NA; named once; T2 keeps `no` | (b) |
| free and reviewed | several; T's text gone | migrate / cg | r10_loser(_cg) | X contested and named. T is named "not carried" in migrate mode; in cg mode T is dropped silently, as on main | X (b); T (c) / (d) |
| used by an exact join (reviewed) | none | migrate / cg | r10_exactbest(_cg) | XC NA; T2 keeps `no` | (a) |
| used by the migration | none | migrate | r9_fb_usedbest | QN NA; T2 keeps `no` | (a) |
| free orphaned line row | one | migrate | r9_fb_orphan | QO takes L3's `no`, as on main | as round 9 |
| unreviewed, used by an exact join; X's owner also present | one (the owner) | migrate / cg | r10_unrev, r10_unrev2 (_cg) | the owner takes X; CB NA | (a) |
| **unreviewed, used by an exact join; next best is X `yes`, whose text is gone** | none | migrate | r10_unrev_del | CB NA; X named "not carried" | (c) |
| the same | none | **cg** | **r10_unrev_del_cg** | **CB NA; X's `yes`, notes and quote dropped, no warning. main carries X to CB** | **fails (d)** |
| **unreviewed and free (two sentences merged into one); next best is X `yes`** | none | migrate | r11_merge | merged row NA; X named "not carried" | (c) |
| the same | none | **cg** | **r11_merge_cg** | **merged row NA; X dropped, no warning. main carries X to the merged row** | **fails (d)** |
| free, holding notes with a machine verdict or none | several | migrate / cg | **r11_notes_auto, r11_notes_na (_cg)** | **both rows NA; notes and quote gone, no warning in either mode. main gives both** | not a protected verdict; see finding 2 |
| line-shaped rows in a cg audit | — | synthetic | r9_fb_usedbest_cg, r9_fb_orphan_cg | — | unreachable: a branch-written audit has no line rows. Ignored |

Checked and correct inside 11f7bd9:
- a row proposes at most once;
- a proposal needs `has_manual` and an unused best;
- `contested` is taken before `want` is filtered, so a contested row reaches no row;
- the contested warning is filtered to human verdicts, and so is `lost`, so the two never name one row twice;
- in migrate mode every unused, uncontested human row is named;
- document order decides nothing, because `used` holds only exact and migration matches when the proposals are made;
- `min_similarity = 1` skips the block, leaving `contested` empty;
- `.row[best]` equals `best`.

## Findings

- **[severity: bug]** R/audit.R:339-343 with R/audit.R:369-384. A review whose best proposer took nothing is dropped silently outside migrate mode, where origin/main carries it.
  - **The defect.** Round 10's second fix makes a row whose best old row is unreviewed take nothing. That is correct, but the reviewed row it would have reached is then neither carried nor named. The only warning covering an unused review (`lost`) runs in migrate mode only.
  - **Measured on an audit the branch wrote** (`_cg`):
    - `r11_merge_cg`: an unreviewed sentence Y and X `yes` are merged into one sentence. That sentence scores best on Y, so it gets nothing, and X's `yes`, notes and quote vanish with no warning.
    - `r10_unrev_del_cg`: Y is unchanged and X is rewritten into a sentence closer to Y. The result is the same.
  - **On origin/main**, both cases give X's review to that sentence.
  - **Why it is not covered by what was accepted.** The accepted silent drop is "a review whose text is gone ... as on origin/main", and origin/main does not drop this one. In migrate mode the same cases are named (r11_merge, r10_unrev_del), so only every update after the first is silent.
  - **Remedy.** Not carrying the review is right. The defect is that nothing says so. Suggested fix: in every mode, name each protected old row that some unmatched row scored at or above `min_similarity` on but that ended unused.
  - **Rule:** code-check.md, "A guard's scope, escape hatches, and remedies" (the fix added a drop path, and the naming guard's scope, migrate mode only, was not widened to cover it).

- **[severity: bug]** R/audit.R:357-358. A contested old row's human notes are lost silently, in both modes.
  - **The defect.** A row is proposed when it holds any manual work (`has_manual`: a verdict, a quote or notes). A contested row then goes to nobody, but the warning names it only when its verdict is yes, no, corrected or context.
  - **Which rows this loses.** Notes can only be written by a person (the review app's Notes box). They often sit on an `auto` or `no_match` row, or on a row with no verdict. When such a row is contested, both new rows come out with no notes, no quote and no warning.
  - **Measured.** In `r11_notes_auto(_cg)` and `r11_notes_na(_cg)`, origin/main gives the notes to both rows, and round 9's branch gave them to one.
  - **Why it is not covered by what was accepted.** The accepted reason for not naming machine verdicts is that the next `crd_aud_verify_all()` redoes them. That does not reach notes.
  - **Remedy.** Name contested rows by `has_manual` (or by non-NA notes), not by human verdict alone. The `lost` warning's filter has the same shape, but it predates this fix.
  - **Rule:** code-check.md, "A proxy is not the property" (a human verdict stands in for "holds human work", which is the property `has_manual` tests when choosing what to propose).
