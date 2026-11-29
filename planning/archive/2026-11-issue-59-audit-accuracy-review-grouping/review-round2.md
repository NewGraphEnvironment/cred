# Code check, round 2 (#59 branch, against origin/main a450e53)

## Checklist read

- code-check.md: prose of every H3 under `## Mechanisms` (14), table rows skipped. Other sections: not read (none named a tool or shape in this diff).
- code-check-r.md, by heading: "Read-back shape must match write-back shape", "`match()` treats NA as a matchable VALUE, so two unknowns join to each other", "`[[` on a named ATOMIC vector with an absent key is an error, not `NULL`", "`ifelse()` with an all-NA test returns a logical vector, whatever `yes` and `no` are", "`nzchar(NA)` is TRUE — non-empty checks silently pass NA". The rest were judged from the index (about 175 not read in full).
- code-check-shell.md, code-check-spatial.md: none read; the diff uses none of their tools.

Index, diff and changed files read from file.

## Round-1 fixes

1. `check_no_match = FALSE`: holds. `nomatch_rows` is all FALSE, so `key_nomatch` is empty, and both `abstract_check` writes are guarded or loop over nothing.
2. Migration: it now takes every legacy row, but two problems remain. One is the same defect one column over; the other is a new gap in the conflict rule. Findings 1 and 2.
3. `.rmd_paragraphs`: the mid-paragraph rule now also swallows a closing fenced-div `:::`, which pandoc treats as the end of the paragraph. Finding 3.

## Findings

- **[severity: bug]** R/audit.R:202-212 — The migration carries a human verdict when the old rows' *reviewed* verdicts agree. It does not check that every old row it merges was reviewed. Probed in a worktree: old row A (line 1, sentence 1) was `yes` and old row B (line 2, sentence 2, same key, same paragraph) was unreviewed (`NA`). The joined row holds both sentences and comes out `verified = "yes"`. So a sentence nobody checked against the source is now marked confirmed. Because `yes` is a protected status, no automated function will look at it again. That is the exact failure the package exists to catch, and nothing warns about it. The rule should be that all merged rows carry the same human verdict, with no unreviewed or machine-verdict rows among them. Otherwise leave the row unreviewed and name it in the warning, as is already done for conflicts.
  - **Rule:** code-check.md "A proxy is not the property"

- **[severity: bug]** R/audit.R:214 (also 207-209) — `claim_type` still comes from the first merged row only: `e$claim_type[1L]`. This is the round-1 defect (only the first line used) one column over. Probed: old row 1 had `claim_type = NA` and old row 2 had `"numeric"`. The migrated row gets `NA`, so the hand-entered value is lost. The same happens with `quote` and `page_or_section`: they come from `human[1L]`, so when two agreeing reviewed rows recorded different quotes or locations, the second is dropped. Only `notes` keeps every row's value.
  - **Rule:** none

- **[severity: fragile]** R/rmd.R:141,161 — `:::` is in `is_alone`, but under the round-1 rule a marker in the middle of a paragraph never starts a block. So a fenced div's closing fence written straight after its content, which is the usual layout and the one pandoc's manual shows (`::: {.rmdnote}` / text / `:::`), is joined into the paragraph. Probed: the paraphrase came out as `"Beaver dams raise ... [@jones2019BeaverEcology]. :::"`. Pandoc ends the paragraph at that fence. Two consequences. Every cited sentence that closes a fenced div is stored with a trailing ` :::` and no longer matches its old paraphrase exactly. It then goes through the migration, which drops its machine verdict (`auto`/`no_match`), so it has to be verified again. And prose on the line after the fence, with no blank line, is joined into the same sentence. A fence-only line (`^\s*:::+\s*$`, no attributes) needs to end the paragraph, as `is_break` lines do.
  - **Rule:** none
