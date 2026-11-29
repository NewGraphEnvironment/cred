## Checklist read

- code-check.md: I read the `## Mechanisms` intro and the H3 prose of "A guard that fails toward pass" and "A fixture that cannot reach the failure mode" (first part), plus "A proxy is not the property" in full. I did not read the evidence tables, the other 11 Mechanisms H3s, or the stand-alone, Security and Spreadsheets sections (38 H3s in the file, 35 not read in full).
- code-check-r.md: no heading read in full. These shapes were checked against the index lines, and none applies:
  - `%in%` against a set, with `!is.na()` guarding it;
  - `match()` over `.row` integers, which never hold NA;
  - `unique()` before `length(unique(ev)) == 1L`;
  - `which()` over a logical mask;
  - `existing$verified` being NULL. This gives `logical(0)` in `has_manual`, the same as on origin/main, and cred always writes the column.
- 134 headings not read.

index, diff and changed files read from file.

## Method

Worktrees under the scratchpad (`rv9/`): `br` = ced1e52 and `main` = a450e53. Both were removed afterwards.

- The round 8 harness was copied to `rv9/h` with its 51 scenarios. I added seven (`r9_*`; the `_cg` one is synthetic and ignored). All were written on main and updated on main and on the branch (`out.txt`).
- `rv9/n/new9.R` repeats one case on an audit the branch wrote itself (`claim_group` present).
- `test-audit.R` on ced1e52: 0 failed, 0 errors (`NOT_CRAN=true`).

Every protected-verdict scenario that failed in round 8 now holds:
- `a2n_*`, `a1n_theft`, `a0_nt_*`, `a0_nsib_t`: T2 keeps its own verdict, notes and quote. J carries X's verdict, or is left unreviewed with a warning and the edited line's review named.

## Enumeration

Reachability:
- An old audit is `distinct()` on (section, key, paraphrase), both as main's `crd_aud_write()` wrote it and through main's `crd_aud_upd()`. So `same_text` has at most one row.
- `.legacy` is `unique()`d, so no line can be held by its own row twice.
- Line status O (the text is held by the row's own exact_row) arises only under E1. This is reachable through `.aud_scan`'s union of the old paraphrases of a sentence repeated in a section.

E is the row's exact_row: E0 none, E1 a row that is one of its own line texts, E2 a row that is not. Line statuses:
- U: an unused exact row, taken.
- O: held by its own exact_row.
- H1: held by another joined row.
- H3: held by a one-line row's exact join.
- N: no exact text.

| E | lines | found ∪ seen | scenario | branch ced1e52 | property |
|---|---|---|---|---|---|
| E0 | U,U | same human | a0_all_same | carried | (a) |
| E0 | U,U | mixed (h+h, h+m) | a0_all_hh, a0_all_hm | unreviewed + warning | (b) |
| E0 | U,U | machine only | a0_all_mach | cleared, no warning | nothing protected |
| E0 | U,N | any human | a0_some_*, a0_nown, a0_nsib, a0_nt_*, a0_nsib_t | not covered: unreviewed + warning; the N line's old row is named "not carried"; neighbour T2 keeps its own | (b) + (c) |
| E0 | U,H1 | any | shared_frag, o_u_h1 (P2 row), r9_seen_only_rev (P1 row) | not covered: unreviewed + warning; the taker decides over its own found ∪ seen | (a)/(b) |
| E0 | U,H3 | same / mixed | h3_a0_same, h3_a0 | unreviewed + warning; the one-line row keeps its review, as on main | (a)/(b) |
| E0 | H only (found empty) | human | h_all, r9_seen_only | nothing absorbed, no warning on this row; each old row is on its taker | (a) for every old row |
| E0 | N only | human | a0_none | nothing absorbed; every old row named "not carried" | (c) |
| E1 | O,U,U | same / mixed / machine | a1_some_same / a1_some_hh, a1_some_hm / a1_some_mach | carried / warning / cleared | (a)/(b) |
| E1 | O,H1,U | mixed (seen has the taken L1 `no`) | h1_o_u | P2 row carries `no` from {L1,F}; J unreviewed + warning | (a)/(b) |
| E1 | O,N,N | same | a1_none_same | carried from X | (a) |
| E2 | U,U | same / mixed / h+NA | a2_all_same / a2_all_hh / a2_all_hm | carried / warning / warning; edited one-liner ONEr left NA (its best row X is on the warned J) | (a)/(b) |
| E2 | N,N | same / with T neighbour | a2_none_same, a2n_theft_yes/no, a1n_theft | J carries X; T2 keeps its own | (a) |
| E2 | N,N, old line rows `no` | X yes | a2_none_hh | J `yes` from X; the line rows named "not carried" | (a)+(c) |
| E2 | H3,N | same | h3_a2, h3_a2_t | J carries over {X, held FRAG row}; FRAG and T2 keep theirs | (a) |
| E2 | N, T deleted | yes / no | a2n_tdel_yes/no | J carries X; T named "not carried" | (a)+(c) |
| non-joined, migrate | exact | — | one_exact, h3_* one-liners | as main | (a) |
| non-joined, migrate | fuzzy to own row | — | one_fuzzy | as main | (a) |
| non-joined, migrate | deleted | — | one_gone, r9_deleted | named "not carried" (main drops it silently) | (c) |
| non-joined, migrate | fuzzy to an orphaned line row of an edited wrapped paragraph | — | r9_fb_orphan | one-liner takes L3's `no`, as main does | as main |
| non-joined, migrate | **fuzzy whose best was taken by the migration** | T `no` | **r9_fb_usedbest** | **new sentence QN takes T's `no`, notes and quote; T2 (T edited) left NA; no warning** | **fails**: T is not (a), (b) or (c); main gives T2 its `no` |
| non-joined, migrate | **fuzzy, an old row that is the best match of an earlier row and of its owner** | T `no` | **r9_fb_order** | **QN takes T; T2 NA; no warning** | **fails** as above; main gives both |
| claim_group present (written by the branch) | same as r9_fb_order | T `no` | new_fb_order (`rv9/n`) | QN `no`, T2 NA, no warning | the same defect outside migration |
| claim_group present | — | — | cg_wrap, cg_two | migration off (`migrate` FALSE: `mig_rows` empty, the second warning skipped) | — |

Inside ced1e52 every migration cell holds:
- **seen.** Every seen row is used after the line loop, because an unused exact-text row is always taken. So the paragraph fallback can never take a row that a joined row's verdict was decided over.
- **What reaches a row.** Notes and quote come only from `found`, which is exact texts of the row's own claim.
- **Every used human row is accounted for.** It is decided by a joined row (carried, or warned, since any human row raises the warning), or carried by a one-line row's exact or fuzzy match.
- **The second warning** covers the rest.

The only failing cells are in the one-line fallback, which predates round 8.

## Findings

- **[severity: bug]** R/audit.R:315-337, the paragraph-level fuzzy fallback for non-joined rows. It came in with the plan-review fix "uses each existing row once" (NEWS line 36), not with ced1e52.
  - **The defect.** The candidate pool is `has_manual & same_claim(i)`, so it excludes every used row. Rows are served in document order. When an unmatched new row's best match was already taken, it falls to the next-best unused row. When it comes before the old row's real owner, it takes that row outright. Either way the owner (an edited sentence) silently loses its protected verdict, and the verdict, notes and quote land on a different claim.
  - **Measured on a real pre-0.11.0 audit** (`r9_fb_usedbest`). Old rows: P1's lines L1 `yes` and L3 `yes`, and T `no`. v2 keeps P1, adds a new one-liner QN that shares T's and L1's opening words, and rewords T to T2.
    - QN ties L1 and T (7/8). L1 was taken by the migration, so QN takes T's `no`, notes and quote.
    - T2 is left NA, with no warning, and T is not named "not carried" because it counts as used.
    - origin/main gives T2 its `no`. It also gives QN L1's `yes`.
  - **Same mechanism without the migration's help** (`r9_fb_order`, v1 = T `no`, v2 = QN then T2). QN takes T and T2 loses it. origin/main gives the review to both.
  - **On an audit the branch wrote** (`new_fb_order`, claim_group present), the result is identical.
  - **Why it matters.** In migrate mode this breaks the property: T ends in none of (a), (b) or (c). It also breaks "non-joined rows behave as on origin/main or are named". Outside migration it converts main's copy into a move away from the owner. Round 8 flagged this shape in the line pass (finding 1: "best among unused rows" standing in for "best match"; finding 2: the first claimant wins whatever the owner).
  - **Options:**
    - Score each unmatched row against every `has_manual` row of its section and key, used or not, and take nothing when the best is used.
    - Give an old row that is the best of more than one unmatched row to none of them, and name it. In migrate mode the second warning would then cover it; outside it, a warning would be needed.
    - Alternatively give it to all, as main does.
  - **Rule:** code-check.md, "A proxy is not the property"

No defect inside ced1e52's own lines. Checked:
- the `else if` exact_row stand fires only under E1;
- `seen` collects only same-claim exact texts;
- `ev` is decided over `unique(c(found, seen))`, and its verdict is carried only when one value is human;
- `found` empty skips the row without touching any old row;
- the second warning runs after the fallback, in migrate mode only, over unused human rows;
- roxygen and comments match the code.
