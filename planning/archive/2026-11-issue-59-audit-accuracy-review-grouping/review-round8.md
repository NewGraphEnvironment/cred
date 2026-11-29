## Checklist read

code-check.md: the preamble, the `## Mechanisms` intro and "A proxy is not the property" read in full; the opening paragraphs of "A guard that fails toward pass", "A fixture that cannot reach the failure mode", "A guard's scope, escape hatches, and remedies", "Zero-length, empty, and unset are three different things" and "One fact derived twice" read. The other 9 Mechanisms H3s, their evidence tables, and the 24 stand-alone/Security/Spreadsheets headings were not read. code-check-r.md: none read in full this round. The shapes in a3e518a (`%in%` on a value guarded by `!is.na()`, `unique()` then an NA filter, `which.max()` over a non-empty vector) were checked against the index lines for `match()` NA and zero-length `paste()`, and no heading applies. 134 code-check-r.md headings not read.
index, diff and changed files read from file.

## Method

Worktrees under the scratchpad (`rv8/`): `br` = a3e518a, `main` = a450e53, `fx` = a3e518a plus a probe patch (described under Finding 1). All were removed afterwards. The round 7 harness was copied to `rv8/h` and re-run as instructed (`out.txt`). Diffed against `rv7/h/out.txt`, only `steal_yes`, `steal_no` and `shared_frag` changed, all as round 7's fix intended: T2 keeps its verdict, notes and quote; J carries `yes` from its own rows; the second paragraph of `shared_frag` is left unreviewed with the warning. The other 31 scenarios are byte-identical.

17 scenarios were added to `rv8/h/scen.R` (output `out8.txt`, `out8b.txt`). Text is as in round 7: P1 is sentence S wrapped over 3 lines, with the key on lines 1 and 3 (old rows L1 and L3). ONE is S on one line (old row X). T is another sentence with the same key and section that shares S's opening words; it is reworded to T2 in v2. Three new texts:
- FRAG is P1's first line standing alone as a one-line paragraph.
- P2 is a second wrapped paragraph that shares P1's first line.
- P1e / P1t / P1own are P1 with one key line edited: toward line 3, toward T, or lightly.

## Enumeration

The new axis is each line's exact-text status in the exact pass:
- U: an unused exact old row, taken.
- O: the text is held by this row's own exact match. This is reachable only under A1, where line text = P.
- H: the text is held by another claim: H1 another joined row's line, H2/H3 another row's exact join (code-identical: the row is in `used` from the left_join and is not `exact_row[m]`).
- N: no exact text, so the line goes to the fuzzy pass. Its outcome is written N(own) when it finds its own old row, N(other) when it takes another claim's row, and N(none) when it finds nothing.

A is the paragraph's exact join (A0 none / A1 own line / A2 other row), as in round 7. Property: (a)/(b)/(c) for every protected old row, plus clause 2 (no row gets another claim's notes, quote or verdict that origin/main gave to a different new row).

| A | line statuses | verdicts | scenario | branch (a3e518a) | origin/main | property |
|---|---|---|---|---|---|---|
| A0 | U,U | same / mixed / h+m / machine | a0_all_* (r7) | as round 7 | as round 7 | holds |
| A0 | U,N(none) | various | a0_some_* (r7) | as round 7 | as round 7 | holds |
| A0 | U,N(own) | yes,yes | a0_nown | J `yes`, notes/quotes of L1+L3 | lines `yes`,`yes` | (a) |
| A0 | U,N(own, best is J's other line's row, which `used` excludes) | yes,yes | a0_nsib | line 1' takes L1 (score 0.4, the only unused row), J `yes` | line 1' takes L3 (0.8), L1 dropped | holds (a); differs from main only in absorbing L1, same claim |
| A0 | U,N(other: best is J's own row L3, excluded; a 0.4 tie with T broken by row order) | L1 yes, L3 yes, T no | **a0_nsib_t** | **J unreviewed + warning with T's notes; T2 gets L1's `yes`, notes and quote, with no warning** | T2 `no`; line rows `yes` (L3) | **fails**: L1's `yes` is carried onto another claim (not (a), (b) or (c)); T's `no` is lost from T2 silently (clause 2) |
| A0 | U,N(other: best is T even on main) | yes,yes,T yes / T no | **a0_nt_yes / a0_nt_no** | J takes T. `yes`: J carries `yes` with T's quote and notes; T2 is NA, silent. `no`: J unreviewed + warning; T2 NA, silent | line 3' row and T2 both get T | **fails clause 2**: T2 loses a protected verdict main kept; with `yes`, T's verdict is also carried onto a different claim |
| A0 | U,H1 | yes,yes,F yes | shared_frag (r7) | second paragraph unreviewed + warning; T2 keeps | kept | (a)/(b) |
| A0 | H3,U | yes,no / yes,yes | h3_a0, h3_a0_same | FRAG row carries L1's verdict; J unreviewed + warning, L3's notes kept | kept | (a)/(b), accepted conservative |
| A0 | H3,H3 | yes,no | h_all | both one-line rows carry their own verdicts; J NA, nothing absorbed | kept | (a) |
| A1 | O,U,U | various | a1_some_* (r7) | as round 7 | as round 7 | holds |
| A1 | O,U,U + P2: H1,U | X,L1,L3 yes; F no | o_u_h1 | J `yes` from {X,L1,L3}; P2 row unreviewed + warning (F `no` absorbed) | kept | (a)/(b) |
| A1 | O,H1,U (P2 first) | X yes, L1 no, L3 yes, F no | h1_o_u | P2 row `no` from {L1,F}; J `yes` from {X,L3} | kept | (a) |
| A1 | O,N(none),N(none) | X yes / auto | a1_none_* (r7) | as round 7 | as round 7 | holds |
| A1 | O,N(other: best is X, excluded) | X yes, T no | **a1n_theft** | **J unreviewed + warning with T's notes; T2 NA, silent** | lines take X; T2 `no` | **fails clause 2** (T2 loses `no`); X's `yes` lost to a spurious conflict |
| A2 | N(none) / N(own) lines | various | a2_* (r7) | as round 7 | as round 7 | holds |
| A2 | N(other: best is X, excluded),N | X yes, T yes | **a2n_theft_yes** | **J `yes` with T's quote and notes; T2 NA, silent** | lines `yes` (X); T2 `yes` | **fails**: T's verdict and quote carried onto another claim, T2 loses them |
| A2 | same | X yes, T no | **a2n_theft_no** | **J unreviewed + warning; T2 NA, silent** | J lines `yes`; T2 `no` | **fails clause 2** |
| A2 | same, T deleted in v2 | X yes, T yes / no | **a2n_tdel_yes / _no** | `yes`: J carries `yes` with T's quote joined. `no`: J unreviewed + warning | J lines `yes` (X); T dropped | `yes` **fails** (a): T is carried, not dropped, onto a different claim; `no`: (b) holds, but X's `yes` is lost to a deleted sentence's verdict |
| A2 | H3,N(none) | X no, FRAG no | h3_a2 | J `no`, FRAG `no` | kept | (a) |
| A2 | H3,N(none) + T | X yes, FRAG yes, T no | h3_a2_t | J `yes`, FRAG `yes`, T2 `no` (L3 scores 0.2 against T) | kept | (a) |
| non-joined / non-migrate | — | — | one_*, cg_* (r7) | unchanged | — | holds |

Unreachable: O without A1 (O requires `exact_row[m] %in% same_text`, i.e. line text = P). H and U for one line, since the old audit is `distinct()` on (section, key, paraphrase), so `same_text` has at most one row. Two O lines in one row, since `.legacy` is `unique()`d.

Every cell reached only through U, O and H holds. Every failing cell has an N line whose fuzzy pass had to look past a row this same joined row already holds.

## Findings

- **[severity: bug]** R/audit.R:257-266 (fuzzy pass), with :331 (the paragraph fallback running after it). Round 7's mechanism survives in the fuzzy pass. The candidate pool is `same_claim(i) & has_manual`, which excludes every row in `used`, including the rows this same joined row already holds. These are its own `exact_row[m]` (A1/A2) and the old rows its other lines took in the exact pass. So a line with no exact text (N) whose best match is one of its own rows cannot pick that row. It takes the next-best unused row of the same section and key instead, which is another claim's row. origin/main picks the best over all candidates: the line's own row. Measured:
  - `a2n_theft_yes`: old ONE=`yes`, T=`yes`; v2 rewraps S and rewords T. This is round 7's `a2_none_same`, with only a neighbour added. J's line 1 scores 1.0 against X (excluded) and 1.0 against T, and takes T. J carries `yes` with T's quote and notes as evidence. T2 is left NA with no notes and no warning. origin/main gives J's lines X's `yes` and T2 its own `yes`.
  - `a2n_theft_no` and `a1n_theft` (T=`no`): J's own `yes` is lost to the conflict warning, and T2 silently loses `no`.
  - `a2n_tdel_yes` (T deleted): T's verdict and quote are carried onto J where origin/main drops them.
  - `a0_nsib_t` (A0, line 1 edited toward line 3): the line's best is L3 (0.8), which line 3's exact match already holds. It falls to a 0.4 tie between L1 and T, broken by old-row order, and takes T. The paragraph fallback then gives T2 L1's `yes`, notes and quote: a protected `no` is replaced by another claim's `yes` with no warning naming T2. That is the costly direction for this package.

  The precondition "best among unused rows" stands in for "best among this line's candidates". The two differ exactly when the best is a row this joined row already absorbed. That is the fuzzy-pass twin of the exact-pass rule a3e518a added ("found no unused exact row" versus "has no exact old row").

  One option, probed: score the line against every `has_manual` row of its section and key, used or not. If the best is in `c(exact_row[m], line_row[[m]])`, the line counts as found by that row (`found` is already deduplicated). If the best is another claim's used row, leave the line unfound. Otherwise take it. On the probe worktree this fixed all seven failing scenarios (T2 keeps its verdict, notes and quote; J carries `yes` from X alone, or from L3) and changed no other harness scenario. It changes one existing test, "crd_aud_upd matches unchanged lines exactly before fuzzy-matching edited ones": line 1' is now found by L3, so L1's `no` is dropped (as origin/main drops it) instead of absorbed with the warning. Whoever fixes this should decide whether that test's conservative outcome must survive. If it must, an own-best line should be left unfound (no hunt, not covered) instead of counted found.
  - **Rule:** code-check.md, "A proxy is not the property"

- **[severity: bug]** R/audit.R:236-272 versus :331. The line passes for migrating rows run to completion before the paragraph fallback considers any non-migrating row, and each old row is used once. So in a clash a line beats a non-migrating row whatever the score or document order. Where a reworded line's best match really is another claim's row (`a0_nt_yes`, `a0_nt_no`: line 3 reworded toward T, T reworded to T2), origin/main gave T's row to both the line and T2. The branch gives it to J only. T2 silently loses its protected verdict, notes and quote. With T=`yes`, T's quote becomes evidence on J's row, which J carries as reviewed. The accepted "line-level fuzzy looseness as on origin/main for lines with no exact old row" covers the line taking T. It does not cover T2 losing T, which origin/main never did. A conservative ordering would leave the line unfound (J then not covered, so it warns) when an unmatched non-migrating row of the same section and key scores the same old row at least as high. That keeps T on T2, as origin/main does, and only adds a warning on J. This is pre-existing since round 4's two-pass design, not introduced by a3e518a, but it lies inside the property this round checks.
  - **Rule:** none

No defect inside a3e518a's own lines. Checked:
- `blocked` is set only in the exact pass and excludes the line from the fuzzy pass.
- The O branch fires only when the line text is P, and `exact_row[m]` is already in `used`.
- `same_text` has at most one row, given the old audit's `distinct()`.
- `found <- unique(...)` removes only the O duplicate, so a single-row `e` still carries candidates.
- `covered` stays TRUE under A1/A2 when a line is H. The H row keeps its verdict on its own claim, so this is (a), as the H scenarios measure.
