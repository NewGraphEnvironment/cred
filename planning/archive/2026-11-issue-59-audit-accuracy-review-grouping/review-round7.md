## Checklist read

code-check.md `## Mechanisms`: intro and "A proxy is not the property" read in full; the opening paragraphs (rule and remedy) of the other 13 read: A guard that fails toward pass; A fixture that cannot reach the failure mode; Verification that reads its own output; A guard's scope, escape hatches, and remedies; A fix lands in one of two callers that share a harness; Restore the bug and prove the guard fires; A shared working tree, and what generators leave in it; A wrapper's exit is not the work; Zero-length, empty, and unset are three different things; The probe is broken before the world is; Written data outlives the fix; Serialization loses meaning silently; One fact derived twice. Their evidence tables not read. code-check-r.md: none read in full this round (no shape in the round-6 fix matches a heading not already covered in round 6: `match()` NA, zero-length `paste()`, `$` partial match, `nzchar(NA)`); 134 code-check-r.md headings and 24 code-check.md stand-alone/Security/Spreadsheets headings not read.
index, diff and changed files read from file.

## Method

Worktrees under the scratchpad (`rv7/`): `br` = 193e25f (branch HEAD), `pre` = 587993b (before round 6), `main` = a450e53 (origin/main). Old audits written with origin/main's `crd_aud_write()` (line-based, no claim_group) so every run is migrate mode, except the `cg_*` scenarios, which add a `claim_group` column (non-migrate). Harness `rv7/h/` (`scen.R`, `step.R`, `show.R`, output `out.txt`): verdicts, notes (`n:<pattern>`) and quotes (`q:<pattern>`) assigned to old rows by an ordered fixed-string pattern list. 34 scenarios, each run on origin/main and the branch; the three theft scenarios also on 587993b.

Text: `P1` = a 3-line wrapped sentence S with the key on lines 1 and 3 (old rows L1, L3); `ONE` = S on one line (old row X); `T` = a different sentence with the same key and section, sharing most of S's words, reworded to `T2` in v2 (so its own exact join fails and it relies on the fuzzy fallback).

## Enumeration

A = exact join of the joined row's whole paraphrase: A0 none; A1 an old row that is one of its own lines' paraphrases (S also stands alone on a line in v2, so the fresh row's `.legacy` includes S); A2 an old row that is not (S stood alone in v1 only, or the one-line copy is reworded/deleted). B = its lines' old rows found. C = verdicts of the absorbed rows. Outcome per the code: with A1/A2 `covered` is always TRUE; with A0 it is TRUE only for B=all.

| A | B | C | scenario | branch outcome | origin/main | property |
|---|---|---|---|---|---|---|
| A0 | all | same human | a0_all_same | carried `yes`, notes/quotes joined | each line row `yes` | (a) |
| A0 | all | mixed human | a0_all_hh | NA + warning | lines `yes`, `no` | (b) |
| A0 | all | human + machine/NA | a0_all_hm | NA + warning | `yes`, `auto` | (b) |
| A0 | all | machine only | a0_all_mach | NA, no warning, notes kept | `auto`, `no_match` | vacuous |
| A0 | some | same human | a0_some_same | NA + warning; unfound L3 `yes` dropped | L3 dropped too | (b) for L1, (c) for L3 |
| A0 | some | mixed | a0_some_hh | NA + warning; L3 `no` dropped | L3 dropped | (b)/(c) |
| A0 | some | machine only | a0_some_mach | NA, no warning; unfound L3 `yes` dropped | L3 dropped | (c) |
| A0 | none | n/a (nothing absorbed) | a0_none | NA; L1 `yes`, L3 `no` dropped | both dropped | (c) |
| A1 | all | any | steal_yes, steal_no | **only reachable through the defect below**: line S cannot find X (in `used`; the old audit is distinct on (section, key, paraphrase), so no second exact row exists), so "all" means line S fuzzy-took a row of another claim | — | see finding |
| A1 | some | same human | a1_some_same | carried `yes` (X + L1 + L3) | three rows `yes` | (a) |
| A1 | some | mixed human | a1_some_hh | NA + warning | `yes`, `no`, `no` | (b) |
| A1 | some | human + machine | a1_some_hm | NA + warning | kept | (b) |
| A1 | some | machine only | a1_some_mach | NA, no warning | `auto` x3 | vacuous |
| A1 | none | same human (X alone) | a1_none_same | carried X's `yes` | X's `yes` copied to 3 rows | (a) |
| A1 | none | machine only | a1_none_mach | NA (machine cleared, accepted) | `auto` | vacuous |
| A1 | none | mixed | unreachable | absorbed set is {X} alone, one verdict | — | — |
| A2 | all | same human | a2_all_same | carried `yes` | line rows `yes` | (a) |
| A2 | all | mixed human | a2_all_hh (= round-6 `del_one`) | NA + warning | lines `no`, `no` | (b) |
| A2 | all | human + NA | a2_all_hm | NA + warning; reworded one-line copy NA (accepted) | kept | (b) |
| A2 | all | machine only | a2_all_mach | NA | `auto` | vacuous |
| A2 | some | same human | a2_some_same | carried `yes`; unfound old line-3 row (other wording) dropped | dropped too (its v2 line fuzzy-matches X at score 1.0) | (a)/(c) |
| A2 | some | mixed (unfound row protected `no`) | a2_some_hh | carried `yes` from {X, L1}; unfound `no` row dropped | `no` row dropped too | (a)/(c) |
| A2 | none | X alone | a2_none_same, a2_none_hh | carried X's `yes`; unfound `no` rows dropped | dropped too | (a)/(c) |
| A2 | none | mixed | unreachable | absorbed set is {X} alone | — | — |
| non-joined, migrate | exact | — | one_exact | `corrected` carried (one row) | same | (a) |
| non-joined, migrate | fuzzy | — | one_fuzzy | `context` carried | same | (a) |
| non-joined, migrate | gone | — | one_gone | `no` row dropped, T kept | same | (c) |
| non-migrate (claim_group) | — | — | cg_two, cg_wrap | migration inert (`mig_rows` is `integer()`, so `exact_row`, `line_row`, the clear and the decision loop are no-ops); joined row exact-matched X keeps X's `yes` with no warning, line rows not absorbed | — | holds: migration does not run (cg_wrap's line-based rows under a claim_group header cannot be written by this cred, which joins paragraphs in the same release that adds claim_group) |

Every reachable cell satisfies the property as stated. The property cannot see the defect below: in `steal_yes` the stolen row's `yes` is carried onto exactly one new row whose absorbed rows all hold `yes`, which is (a), and in `steal_no` it is absorbed into a row left unreviewed with a warning, which is (b). What it cannot express is that the absorbed set holds a row of a different claim.

## Findings

- **[severity: bug]** R/audit.R:225-227 with :231-255 — round 6 dropped the seed that put the exact join's row into the line slot whose text *is* the joined paraphrase (case A1). That slot now starts NA, its exact pass cannot find X (X is in `used` from the left_join), so it falls into the fuzzy pass and takes the best unused `has_manual` row of the same section and key, which is another claim's row. Measured (`rv7/h`, `steal_yes`/`steal_no`): old audit X=`yes`, L1=`yes`, L3=`yes`, T=`yes` (or `no`); v2 = ONE, P1, T2. Branch: J's notes become `n:and grow | n:then grow | n:Juvenile…` and its quote `q:and grow | q:then grow | …` (T's quote is now evidence on S's row), carried `yes`; T2 is left NA with no notes and **no warning**. With T=`no`, J (whose own three rows all say `yes`) is left unreviewed with the conflict warning, and T2 again silently NA. origin/main and 587993b both give T2 its own verdict, notes and quote and J `yes`. Fix: when `exact_row[m]` is non-NA, seed `line_row[[m]][match(paraphrase, .legacy)]` with it (as 587993b did), and take `found <- unique(c(exact_row[m], line_row[[m]]))` so X is not doubled (a doubled X would make `nrow(e) == 1L` false and drop single-row candidates).
  The same hunt exists in a pre-existing, general form, also on 587993b (`shared_frag`): two wrapped paragraphs whose first lines are identical give one old row for that line; the first joined row takes it, the second row's identical line finds it in `used`, falls into the fuzzy pass and takes T's row, so T2 again loses its verdict, notes and quote silently and T's quote is attached to the second paragraph. origin/main never fuzzy-matches a line that has an exact old row (the line row joins exactly), so this is not "line-level fuzzy looseness as on origin/main". The general fix: a line whose text equals some old row's paraphrase in its section and key (used or not) does not take part in the fuzzy pass; if that row is not this row's `exact_row`, the slot stays NA, so the claim is not covered and is left unreviewed with a warning when any absorbed row is human.
  - **Rule:** code-check.md, "A proxy is not the property" (the fuzzy pass's precondition, "found no unused exact row", stands in for "has no exact old row", and the two differ exactly when the exact row was taken by the join or by another claim)
