## Checklist read

code-check.md `## Mechanisms`, all 14 H3s read in full: A guard that fails toward pass; A fixture that cannot reach the failure mode; A proxy is not the property; Verification that reads its own output; A guard's scope, escape hatches, and remedies; A fix lands in one of two callers that share a harness; Restore the bug and prove the guard fires; A shared working tree, and what generators leave in it; A wrapper's exit is not the work; Zero-length, empty, and unset are three different things; The probe is broken before the world is; Written data outlives the fix; Serialization loses meaning silently; One fact derived twice.
code-check-r.md headings read in full: `match()` treats NA as a matchable VALUE; `paste()` with a zero-length argument returns length ONE; `$` on a list partial-matches; `nzchar(NA)` is TRUE. Not read: the remaining 130 code-check-r.md headings and the 24 code-check.md "Rules that stand alone"/Security/Spreadsheets headings (no shape in this fix matches them).
index, diff and changed files read from file.

## Method

Worktrees of 587993b (branch HEAD), 587993b~1 (pre-fix) and a450e53 (origin/main) under the scratchpad. Old audits written with origin/main's `crd_aud_write()` (line-based, no claim_group), so every run below is migrate mode. Harness: copy of r4h (`step.R`, `show.R`) with a new `scen.R`:

```r
P1  <- the three-line wrapped paragraph from r4h (key on lines 1 and 3)
ONE <- paste(P1, collapse = " ")     # the same sentence on one line
verdicts set in the old audit: ONE's row = yes; P1 line 1 row = no; P1 line 3 row = no
r5_both     v1 = ONE, "", P1   v2 = ONE, "", P1      # round-5 case
del_one     v1 = ONE, "", P1   v2 = P1               # one-line copy deleted
rew_one     v1 = ONE, "", P1   v2 = ONE reworded, "", P1
del_wrap    v1 = ONE, "", P1   v2 = ONE              # control
one_to_wrap v1 = ONE (yes)     v2 = P1               # control: plain rewrap
```

Also re-ran the whole r4h corpus (25 scenarios) on 587993b~1 and 587993b: output identical, so the fix changes nothing outside the pre-matched case. In the new set, the fix changes only `r5_both` (yes -> unreviewed with warning, notes of both joined, as intended).

## Sites

| site | holds? | evidence |
|---|---|---|
| left_join (R/audit.R:183) + `used` (:193), non-joined row exact-matched | yes | `del_wrap`: ONE's row carried `yes` onto the one row it alone covers; origin/main identical. P1's line rows dropped, origin/main drops them too (c). |
| left_join + `used`, joined row exact-matched to one of its own lines (`pre_matched`) | yes (fixed) | `r5_both`: branch row NA, notes `note-and grow \| note-Juvenile`, conflict warning (b); before the fix it kept `yes`. |
| left_join + `used`, joined row exact-matched to an old row that is **not** one of its lines (`joined & !is.na(.row) & !pre_matched`) | **no** | `del_one`: origin/main keeps both line rows (`no`, `no`); branch keeps one row `yes` (ONE's verdict) and drops both `no` rows, with no warning. `rew_one`: same, and the reworded one-line copy gets NA with no notes. See finding. |
| pre-seed `lr[match(...)] <- .row` (:229) | yes | Legacy is `unique()`d in `.aud_scan`, and origin/main's write is `distinct()` on (section, key, paraphrase), so neither `match()` target nor the left_join can duplicate; `pre_matched` guarantees `%in%`, so `match()` is never NA and `found` always holds the seeded row. The seeded row is already in `used`, so no later pass can take it again. |
| clear of manual cols + `.old_group` (:234) | yes | Iterates only `mig_rows` (empty outside migrate mode); `.old_group` is all NA in migrate mode, so claim_group numbering is unaffected; `.row` is not cleared but is reassigned from `e$.row[1L]` in the decision loop. `r5_both` shows the cleared verdict decided again over all three rows. `n_migrated` counts pre-matched rows; message only, no data effect. |
| non-migrate mode | yes | `mig_rows` is `integer()`, so `pre_matched`, the pre-seed and the clear are inert; r4h corpus unchanged. |

## Findings

- **[severity: bug]** R/audit.R:220-223 — `pre_matched` tests whether the exact match is one of the joined row's own lines (`paraphrase %in% .legacy`), but the property the round-5 fix needs is "a joined row the exact join matched, in migrate mode, whose lines have old rows of their own". A joined row whose paraphrase equals an old row that is *not* among its legacy lines still skips the line passes: it keeps that row's verdict, and the old rows of its own lines, protected verdicts included, are never absorbed and are dropped silently. The trigger is the round-5 premise one edit later: a sentence that stood twice in one section of the old Rmd (once on one line, once hard-wrapped), whose one-line copy is then deleted or reworded before the first update under this version. Measured (`del_one`): old audit ONE=`yes`, line 1=`no`, line 3=`no`; v2 holds only the wrapped copy. origin/main keeps both `no` rows; the branch writes one row `yes` onto the wrapped paragraph (the text the `no` verdicts were given on) and drops both `no` rows, with no warning. `rew_one` gives the same, with the reworded one-line copy left NA and its notes lost. This holds on 587993b~1 and on 587993b: the fix's predicate is narrower than the class. Simply widening `mig_rows` to every joined exact-matched row is not safe as written: in `one_to_wrap` (the old audit holds only ONE's row) the lines would find nothing, `found` would be empty, the loop `next`s, and the verdict the clear removed would be lost with no warning; that case needs the matched row kept or seeded.
  - **Rule:** code-check.md, "A proxy is not the property"
