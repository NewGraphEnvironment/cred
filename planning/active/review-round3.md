# Code check, round 3 (#59 branch, against origin/main a450e53)

## Checklist read

- code-check.md: the prose of every H3 under `## Mechanisms`. The first four ("A guard that fails toward pass", "A fixture that cannot reach the failure mode", "A proxy is not the property", "Verification that reads its own output") read in full; the other ten read for their opening statement and remedy (about 14 lines each). `## Rules that stand alone`, Security and Spreadsheets not read (no heading names a tool or shape this diff uses).
- code-check-r.md, by heading: "Read-back shape must match write-back shape", "`$` on a list partial-matches, so a longer sibling key answers for a missing one", "`nzchar(NA)` is TRUE — non-empty checks silently pass NA", "`paste()` with a zero-length argument returns length ONE, not zero", "`ifelse()` with an all-NA test returns a logical vector, whatever `yes` and `no` are", "CSV whitespace: `trim_ws` and `strip.white` do not do what the name suggests". The remaining headings (about 150) not read.
- code-check-shell.md, code-check-spatial.md: not read (no shell or spatial code in the diff).

Index, diff and changed files read from file.

## Mechanism

**(a) A many-to-one merge decided over the rows it happened to find, not over the rows it absorbs.** Both round-2 findings and the round-1 migration finding share one assumption: that the set of old rows a joined row is checked against equals the set of old rows it replaces. They are two lists that agree only on the test fixtures. In the migration, the agreement check ("every merged row holds the same human verdict") runs over `hit`, the old rows whose paraphrase equals a legacy paraphrase *recomputed from today's text*. The set the joined row absorbs (and `crd_aud_upd()` then drops) is every old row written from a line of that paragraph. The two coincide only when no cited line was edited since the old audit was written. The fuzzy fallback is the second place: a joined row with no legacy hit takes one representative old row (`which.max`) out of several that each described one line of it.

**(b) The paragraph joiner approximating pandoc's block grammar with line patterns.** Checked against pandoc 3 (`pandoc -f markdown -t native`) case by case. Most of it holds. One case does not and reaches a realistic input (a blockquote holding two paragraphs).

| place (file:line) | holds? | evidence |
|---|---|---|
| R/audit.R:195-235 migration, verdict | **no** | Agreement is checked over `hit` only. Old rows R1 `yes` (line 1) and R2 `no` + note (line 2) of one paragraph, with line 2 edited: the joined row gets `yes`, quote `q1`, no warning, and R2's verdict and note are gone. origin/main on the same input keeps both rows (R2 fuzzy-matched, `no` kept). Reproduced in a worktree. Finding 1 |
| R/audit.R:246-268 fuzzy fallback after migration | **no** | Both lines edited: no legacy hit, so fuzzy picks the single best old row and carries its `yes`. R2's `no` is dropped silently. Reproduced. Finding 1 |
| R/audit.R:209-217 quote / page / candidates | holds | Joined with `.join_distinct`. Candidates carried only when one row. Accepted |
| R/audit.R:221 notes | holds (over `hit`) | Joined. Same partial-set limit as the verdict (Finding 1) |
| R/audit.R:222-227 claim_type | holds | Riskiest of the set. Accepted |
| R/audit.R:228 `.old_group` first non-NA | holds | Old-shape rows come only from audits written before `claim_group` existed, so every `.old_group` in `hit` is NA. After one update no old-shape row survives (unmatched ones are dropped) |
| R/audit.R:229-230 `.row` / `used` | holds | Every hit row goes into `used` |
| R/audit.R exact `left_join` | holds | Fresh is distinct on (section, key, paraphrase), and so is every audit cred wrote, so it is one-to-one |
| R/audit.R `.aud_scan` `distinct(.keep_all = TRUE)` | narrow no | Two paragraphs of one file giving the identical paraphrase for one key keep only the first one's `.legacy`. The second's old rows go unmatched and are dropped. This needs a sentence repeated verbatim, so it is not reported |
| R/audit.R `.claim_group_stable` majority | holds | Accepted design (first claim in document order keeps a contested number) |
| R/audit.R verify_abstract, one abstract to many rows | holds | Each `no_match` row is scored on its own paraphrase. `.token_score(text, tokens)` argument order matches docx.R:110 |
| R/review.R `.review_sort` / `.review_group_rows` / label | holds | Every row of the group comes from the full audit. `tapply` drops NA groups. A group's minimum row_id is a member, so it cannot tie an ungrouped row |
| R/rmd.R `.cit_ext_rmd` `line_num = key_lines[1]` | holds | Used only for ordering |
| R/rmd.R `.cit_ext_rmd` legacy per key line | holds | One `crd_sent_ext_key(lines[l], key)` per line the key is on, on the raw line as the old extractor read it |
| R/rmd.R:141-143 break on blank / hrule / `:::` | partly | pandoc does **not** break a paragraph at a mid-paragraph `***` or `::: note` line (measured: both joined into the Para). The code breaks there, which is safe-side and rare |
| R/rmd.R:141 blockquote `>` separator line | **no** | `> A\n>\n> B [@k].` is two paragraphs in pandoc (measured). `">"` is not blank to `is_break`, so the code joins them into `"A  B [@k]."`. Finding 2 |
| R/rmd.R:144 heading `^\s*#` after blank | narrow no | pandoc needs a space after `#` (`#1 ranked stream ...` is a Para, measured). The code makes it a one-line block and cuts the sentence. Rare in prose, not reported |
| R/rmd.R:145,160 list marker inside a list starts an item | holds | pandoc makes `  2019. The run ...` inside a bullet item a sublist (measured), so it matches the code |
| R/rmd.R:145 list types | narrow no | `a.`, `(1)`, `#.` items on consecutive lines are joined into one paragraph. pandoc (fancy_lists) splits them. Degrades the paraphrase only; not reported |
| R/rmd.R quote lazy continuation / `- ` inside a quote | holds | pandoc joins `> text\n- dash` into one Para (measured), and so does the code |
| R/rmd.R offsets / `findInterval` | holds | Offsets are computed from the same stripped `parts` that build `text` |

## Findings

- **[severity: bug]** R/audit.R:195-235 (migration) and 246-268 (fuzzy fallback): the protected-verdict rule (carry a verdict only when every old row of the paragraph agrees, otherwise warn) is checked against `hit`, the old rows whose paraphrase still equals a legacy paraphrase recomputed from **today's** text. An old row whose line was edited since the audit was written is not in `hit`. If it is the only one with a different human verdict, the other rows' verdict is carried with no warning, and the edited row (verdict, quote, note) is dropped as "no longer in the Rmd". Reproduced in a worktree at 1c2617e. A key is cited on both lines of a wrapped paragraph; the old audit has R1 `yes` (line 1) and R2 `no` with note `absent claim wrong` (line 2); line 2 is edited (`basin` to `basins`). Result: one row, `verified = yes`, `quote = q1`, `notes = NA`, no warning, and its paraphrase now includes the very sentence the reviewer marked `no`. With both lines edited, the fuzzy fallback carries R1's `yes` the same way (one representative of several). On origin/main the same audit and Rmd keep both rows, R2 fuzzy-matched with `no` and its note. So this is a regression, and it is the normal case: `crd_aud_upd()` is run because the text changed. Fix: decide the verdict over every unused existing row of the same (section, citation_key) that the joined row absorbs, not only exact legacy hits. Or, at minimum, warn (with section and key) whenever a row carrying a protected verdict is left unused and dropped, and leave the joined row unreviewed when any such row of the same key is dropped.
  - **Rule:** code-check.md "A proxy is not the property"

- **[severity: fragile]** R/rmd.R:141-143 (`is_break`): inside a blockquote, a line holding only `>` (with or without trailing space) is pandoc's paragraph break. Measured: `> Habitat loss drove the decline\n>\n> Fry counts fell [@k].` is two Paras in pandoc. `trimws(">")` is not empty, so the line is not a break. The `quote` block runs on, and `crd_cit_ext_rmd()` returns `"Habitat loss drove the decline  Fry counts fell [@smith2020SalmonHabitat]."`, two paragraphs joined. When the earlier paragraph lacks a closing period, or the key's sentence is under 40 characters (whole-input fallback), the paraphrase carries text from another paragraph. This is the same defect round 2 fixed for `:::`. Fix: treat `^\s*>\s*$` as a break (or as a quote-paragraph boundary).
  - **Rule:** none
