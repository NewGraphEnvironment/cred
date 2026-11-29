## Checklist read

- code-check.md: I read the `## Mechanisms` intro and the H3 prose of "A guard that fails toward pass" (the first five paragraphs) and "Zero-length, empty, and unset are three different things" (the full text and its table). The other 36 of the file's 38 H3s were judged from the index only.
- code-check-r.md: none read in full this round. The shapes in this code were checked against the index lines below, and none applies:
  - "`ifelse()` with an all-NA test returns a logical vector": `label()`'s test is `!is.na(v) & v %in% hr`, which is never NA.
  - "`$` on a list partial-matches": `existing` is a tibble, which does not partial-match.
  - "`match()` treats NA as a matchable VALUE": `.row`, `used`, `contested` and `reached` never hold NA.
- 134 of the 134 headings in code-check-r.md were not read in full.

index, diff and changed files read from file.

## Method

- Worktrees `rv12/br` (8dd15d8), `rv12/main` (a450e53) and `rv12/pre` (11f7bd9), all removed afterwards.
- Scenario harnesses:
  - `rv12/h`: 12 new scenarios, each in a migrate form and a `_cg` form. They cover notes-only rows, auto+notes rows, an auto row with no notes, a human verdict with no notes (contested, and resembled but best unreviewed), best taken by an exact join, a sentence gone, a review resembled by two rows, and a row that takes one review and resembles another. `step.R` gains `clear` to blank chosen notes.
  - `rv12/h10`: rounds 7-9's migrate scenarios (the a0/a1/a2, h3, o_u_h1, r9 cases) re-run on 8dd15d8.
  - `rv11/h`: re-run as it stands.
- Classifier `rv12/chk/check.R`. It traces `crd_aud_upd()` just before `claim_group` is assigned, reads `used`, `contested`, `lost`, `mig_rows`, `exact_row`, `line_row`, `merged` and the warnings, and gives every old row holding `person` work an end state:
  - (a) its verdict and notes sit on the one new row that took it;
  - (b) it is absorbed into a joined row whose verdict is NA and whose label is named in the conflict warning, with its notes kept;
  - (c) contested and warned;
  - (d) named "not carried";
  - (e) none of these. Outside migrate mode, (e) is allowed only when no new row whose text matches no old row scores at least 0.4 on it. That resemblance is computed independently of `reached`.
- 197 person rows were classified: 108 (a), 29 (b), 19 (c), 39 (d), 10 (e), 0 BAD.
  - No row is in more than one of used, contested and lost.
  - No (d) outside migrate mode lacks an independent resemblance.
  - No (e) is in migrate mode or resembled.
- `rv12/z/z.R`: the same audits with the `notes` column deleted, run on 8dd15d8, 11f7bd9 and a450e53.
- `test-audit.R` on 8dd15d8 with `NOT_CRAN=true`: 0 failed, 0 errors.

## Enumeration

| audit | how the old row is reached | person work | scenarios | end state | correct? |
|---|---|---|---|---|---|
| both | exact join (one-line row) | verdict / notes | one_exact, r10_exactbest(_cg), r10_fair, steal_* | (a) | yes |
| migrate | migration line, covered, one human verdict | verdict | a0_all_same, a2_all_same, h3_a0_same | (a) | yes |
| migrate | migration line, conflicting or partial | verdict | a0_all_hh, a2_all_hh, a0_some_hh (L1), h3_a0, shared_frag, o_u_h1, h1_o_u, r9_seen_only_rev | (b): joined row NA, conflict warning, notes kept; row not repeated in "not carried" | yes |
| migrate | migration line | notes only (or auto+notes) | a2_all_hm, a0_all_hm | notes carried to the joined row (a), or (b) when a sibling holds a verdict | yes |
| migrate | migration exact_row (whole sentence on one line) | verdict | a1_some_same / a1_some_hh, a1_some_hm | (a) / (b) | yes |
| migrate | line edited, so no exact text | verdict / notes | a0_some_hh (L3), a0_none, a2_some_*, a2_none_hh, a0_nown, a0_nsib(_t), a0_nt_* | (d) | yes |
| both | fuzzy, one proposer | verdict / notes only | r10_fair(_cg), one_fuzzy, n5_single_notes(_cg) | (a) | yes |
| both | fuzzy, contested | human verdict (with or without notes) | r10_short(_rev)(_cg), r11_three(_cg), r9_fb_order(_cg), r9_fb_usedbest_cg, n6b_humanonly_contested(_cg) | (c), named once | yes |
| both | fuzzy, contested | notes only / auto+notes | r11_notes_na(_cg), r11_notes_auto(_cg) | (c), labelled `(notes)` | yes |
| both | resembled; its proposer's best is unreviewed and free | yes+notes / yes only / notes only / auto+notes | r11_merge(_cg), n6_humanonly_merge(_cg), n1_merge_notes(_cg), n2_merge_auto(_cg) | (d) | yes |
| both | resembled; best unreviewed | auto, no notes | n2b_merge_auto_nonotes(_cg) | dropped silently | accepted (machine verdict) |
| both | resembled; best taken by an exact join | verdict / notes only | r10_unrev_del(_cg), n3_taken_del(_cg), n3b_taken_del_notes(_cg) | (d) | yes |
| both | resembled by two rows; one takes another review, one's best is unreviewed | verdict | n8_twice(_cg) | (d) once; ZB carried to ZB2 (a) | yes |
| cg | resembled; best a free reviewed row it takes | — | by construction | (d): `reached` is filled before `best` is judged, whatever happens to `best` | yes |
| cg | not resembled (sentence gone) | verdict / notes | n4_gone_cg, n4b_gone_notes_cg, r10_loser_cg (T), n9_take_and_reach_cg (XB) | (e) | accepted |
| migrate | not resembled | verdict / notes | n4_gone, n4b_gone_notes, r9_deleted, one_gone, a2n_tdel_*, r10_loser (T) | (d) | yes |
| cg | line-shaped rows in a cg audit | — | cg_two, cg_wrap | (e) | unreachable (round 11) |
| **both** | **any, with the `notes` column deleted from the CSV** | **verdict** | **z.R: n4_gone, n3_taken_del(_cg), a0_some_hh** | **dropped silently** (11f7bd9 named the migrate ones; a450e53 errors before writing) | **no; see finding** |

Questions from the brief:
- **Migrating joined rows never add to `reached`.** Not reachable outside migrate mode, where `mig_rows` is `integer()`. In migrate mode `lost` ignores `reached`.
- **`min_similarity = 1`.** `reached` is empty, which is accepted.
- **A row named twice.** Not possible:
  - `contested` is `unique()`;
  - `lost` excludes `c(used, contested)`;
  - a proposal requires an unused best, so a contested row is never used.
- **A person row the migration took whose verdict was cleared.** It always lands on the joined row, and it is (a) or (b), for these reasons:
  - it is in `found`, and `found` is a subset of `ev`, so any human verdict sets `any(human)`;
  - the verdict is either carried (all `ev` agree) or cleared with the conflict warning;
  - its notes are joined from `e`, which holds `found`.
- **Migrate-mode conflict warning against the "not carried" warning.** They name disjoint old rows (used vs not used). One section and key can appear in both, as in a0_some_hh, where L1 is absorbed and L3 is unplaced. That is correct.
- **A sentence edited into another claim's exact text.** The exact join matches it, so it proposes nothing, and the old review is dropped silently in cg mode. The result cannot be told apart from deleting that sentence, which is the accepted (e). Not a finding.

## Findings

- **[severity: fragile]** R/audit.R:366-367 with 385-386. When the CSV has no `notes` column, `existing$notes` is `NULL`. `person` is then `logical(0)`, and `logical(n) & logical(0)` is `logical(0)`, so `lost` is always empty.
  - **On 8dd15d8.** An audit with its `notes` column deleted is written with human verdicts dropped and nothing named:
    - in migrate mode: n4_gone (X `yes`, sentence gone), n3_taken_del (X `yes`), and a0_some_hh (L3 `no`, only the conflict warning for L1);
    - in cg mode: n3_taken_del_cg, which is resembled and should be (d).
  - **On 11f7bd9.** The migrate cases were named, because the old filter read only `verified`.
  - **On a450e53.** Every one of these errors before the CSV is written (`Logical subscript has_manual must be size 1 or 2, not 0`), so nothing is lost there.
  - **Other cases on the branch.** Some still error, where an unmatched row's best scores at least `min_similarity` (r11_merge, r10_fair_cg: `missing value where TRUE/FALSE needed` from `has_manual[best]`). That error predates this fix, and erroring is the safe direction.
  - **Reachability.** cred has always written `notes` (checked back to the first commit), so this needs a user who deleted the column, for example in a spreadsheet. Hence fragile, not bug.
  - **Remedy.** One line where `existing` is read: add any absent `manual_cols` column as NA, as is already done for `merged` at R/audit.R:200-202. That makes `person`, `has_manual` and `lost` full-length.
  - **Rule:** code-check.md, "Zero-length, empty, and unset are three different things" (an absent column folded into a zero-length vector, which empties the naming guard instead of failing).
