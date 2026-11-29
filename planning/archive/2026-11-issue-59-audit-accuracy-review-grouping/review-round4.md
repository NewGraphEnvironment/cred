# Code-check round 4 (#59): crd_aud_upd() migration of line-written audits

## Checklist read

- code-check.md: every H3 under `## Mechanisms` read as prose (A guard that fails toward pass; A fixture that cannot reach the failure mode; A proxy is not the property; Verification that reads its own output; A guard's scope, escape hatches, and remedies; A fix lands in one of two callers that share a harness; Restore the bug and prove the guard fires; A shared working tree, and what generators leave in it; A wrapper's exit is not the work; Zero-length, empty, and unset are three different things; The probe is broken before the world is; Written data outlives the fix; Serialization loses meaning silently; One fact derived twice). Also read: Test the cold/create path of idempotent code, not just the warm no-op; An ordered dispatch makes severity ordering load-bearing, and nothing enforces it. Not read: the rest of "Rules that stand alone", Security, Spreadsheets and PDFs (about 25 headings; none names a tool or shape this diff uses).
- code-check-r.md: read `match()` treats NA as a matchable VALUE; `paste()` with a zero-length argument returns length ONE; `$` on a list partial-matches; `sort()` and `order()` collate by `LC_COLLATE`. Not read: about 165 headings (index lines checked; none names a tool or shape in this diff's crd_aud_upd/rmd.R path).
- code-check-shell.md, code-check-spatial.md: no heading read (the diff has no shell or spatial code).

index, diff and changed files read from file

## Method

Two detached worktrees under the session scratchpad: branch HEAD 2529d92 (`r4b`) and origin/main a450e53 (`r4m`). For each case, origin/main's `crd_aud_write()` wrote the audit from a hard-wrapped v1 Rmd, verdicts and notes were set by hand, and then `crd_aud_upd()` ran against a v2 Rmd once with each worktree's code (`r4h/scen.R`, `r4h/step.R`, `r4h/show.R` in the scratchpad). A second script (`r4n/new.R`) ran the branch's own write then update. Test paragraph P1 has three lines, with the key on lines 1 and 3, so it gives old rows R1 and R3.

## Enumeration

| case | property holds? | evidence (old verdicts -> branch result; origin/main result) |
|---|---|---|
| unchanged, agreeing (yes/yes) | yes | carried `yes`; main: two rows `yes` |
| unchanged, conflicting (yes/no), human + machine (yes/auto) | yes | unreviewed, warning; main kept both |
| unchanged, machine only (auto/no_match) | yes (no protected verdict) | cleared, no warning (accepted) |
| one line edited (yes/yes; yes/no) | yes | carried `yes`; yes/no unreviewed with warning |
| all lines edited lightly (yes/yes; yes/no) | yes | same as above |
| key line deleted (yes/no) | as main | R1 `yes` carried; R3 `no` dropped silently, as on main (its line is gone) |
| non-key line deleted or added | yes | carried `yes` (legacy lines unchanged) |
| key line added (yes/yes) | yes | unreviewed, warning; main kept both and left the new line blank |
| key moved to another paragraph | as main | R1/R3 dropped (no fuzzy hit), as on main; the other key's row is now carried by the paragraph-level fallback, where main lost it |
| one line reworded so its fuzzy match fails (yes/yes) | yes | unreviewed, warning (notes kept) |
| both lines reworded, all fuzzy matches fail (yes/no) | as main | both dropped, no warning, as on main |
| rewrap of the paragraph (yes/yes; yes/no) | yes | one line found its row, so partial: unreviewed, warning |
| rewrap onto a single line (yes/no) | as main | identical() skip, general fuzzy fails, same as main |
| sentence repeated, one copy rewrapped (yes/yes) | yes | unreviewed, warning (union of `.legacy` has an unfound line); main kept `yes` |
| **edited line fuzzy-matches the unchanged line's row first (`steal_yy`, yes/yes)** | holds (warning), **regression** | unreviewed, warning; **main kept `yes` on both lines** |
| **same, R1 `no` + R3 `auto` (`steal_na`)** | **no** (silent) | R1's `no` dropped, no warning; main also drops it; exact-first would warn |
| **added line in P1 resembling a line of unchanged P2 (`cross_steal`)** | holds (warning), **regression** | P1 absorbs P2's row and carries `yes`; **unchanged P2 ends unreviewed** and its note moves to P1; main kept P2 |
| **all per-line matches fail, paragraph-level fallback hits one fragment (`general_fb`, yes/no)** | **no** (silent) | joined row gets R1's `yes`, R2's `no` dropped, no warning; main left both lines unreviewed |
| one-line paragraphs (soft-wrapped) | yes | same as main except the documented changes: a blockquote line loses `>` so its `auto` is cleared, and a new row no longer inherits an exact-matched neighbour's review |
| **audit written by the branch itself (0.11.0 shape), multi-line paragraph edited** | **no** | see finding 1 |

## Findings

- **[severity: bug]** R/audit.R:211-231 (migration loop), with R/rmd.R `.cit_ext_rmd` `legacy_paraphrase`. The migration path runs on every audit, not only on audits written before 0.11.0. In an audit written or already migrated by 0.11.0, each row holds the paragraph paraphrase. After any edit to a multi-line paragraph, the exact join fails, `legacy != paraphrase`, and the row enters the migration loop. There the first key line fuzzy-matches the old paragraph row (a line's tokens are all inside its own paragraph). With the key on two lines, the second line finds nothing, because its pool excludes the row just found. The result is `length(found) < length(legacy)`: the human verdict and quote are dropped, and a warning blames "rows written from separate lines". With the key on one line, every machine verdict (`auto`, `no_match`), quote, candidate_quotes and abstract_check is cleared. The message calls these rows "carried from paraphrases written before paragraphs were joined". Measured (`r4n/new.R`, branch write, then one-word edit, then branch update): `yes`+quote went to NA with the warning, both for an edit on a key line and for an edit on the middle non-key line only. `auto`+quote went to NA, no warning, on both one-key and two-key paragraphs. The ordinary paragraph-to-paragraph fuzzy fallback would have carried all of these, as origin/main's fuzzy did for an edited row. This is the steady-state path from 0.11.0 on, not a one-time migration, so every later edit to a wrapped paragraph costs its review. The tests cover the migration only from line-written audits. One option: run the migration only for a pre-0.11.0 audit (one with no `claim_group` column, since the branch's writer always writes it and one update converts every row), or skip it per row when an unused same-claim old row already matches the paragraph paraphrase.
  - **Rule:** code-check.md, Test the cold/create path of idempotent code, not just the warm no-op

- **[severity: bug]** R/audit.R:218-230. A line's fuzzy match runs before later lines' and later rows' exact matches. The docs (and round 3's fix) say each line is matched "as the line-based update matched it (exactly, else by min_similarity)". origin/main ran every exact match first and fuzzy after. Here each line does exact-then-fuzzy in turn, so an edited line can fuzzy-claim the old row an unchanged later line, or an unchanged later paragraph, needed exactly. Measured:
  - `steal_yy`: line 1 edited to resemble line 3, so line 1 takes R3. Line 3 then has only R1 (score 0.2) and the row ends unreviewed with a warning, where main kept `yes` on both lines. An exact-first pass carries `yes`, since line 1 scores 0.4 against R1.
  - `cross_steal`: a line added to P1 takes the row of unchanged P2's first line. P1 carries `yes` with P2's note, and P2, whose text did not change, ends unreviewed. The warning names only "intro: smithKey2020", which is ambiguous between the two rows.
  - `steal_na` (R1 `no`, R3 `auto`): R1's `no` is dropped with no warning. Exact-first would find both rows and warn.
  - Fix shape: one exact pass over every legacy line of every unmatched row, then the fuzzy pass.
  - **Rule:** code-check.md, An ordered dispatch makes severity ordering load-bearing, and nothing enforces it

- **[severity: bug]** R/audit.R:231 then 271-302. A migration row whose lines all fail to match (`length(found) == 0`) falls through to the general fallback. That fallback fuzzy-matches the whole paragraph against single-line fragment rows and copies one fragment's verdict, quote and candidates wholesale. This skips the agreement rule the migration enforces, and its clearing of machine verdicts. It is round 3's mechanism again: a merge decided over the one row it happened to find, not over the rows the paragraph covers. Measured (`general_fb`): a two-line paragraph had R1 `yes` and R2 `no`, was edited and rewrapped so both key lines carry new words, and its paragraph tokens score 0.69 against R1. The joined row gets `yes`, R2's `no` disappears, and no warning fires. origin/main left both lines unreviewed. A wrong `yes` is the costly direction for this package. One option: when `length(legacy) > 1`, let the general fallback mark the row matched but carry no verdict (warn if any same-claim old row was human-reviewed), and clear a machine verdict as the migration does.
  - **Rule:** code-check.md, A fixture that cannot reach the failure mode
