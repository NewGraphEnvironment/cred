# Code-check round 5 — #59 (branch at e32a322 vs origin/main a450e53)

## Checklist read

- `code-check.md`: all 14 H3 under `## Mechanisms` (A guard that fails toward pass; A fixture that cannot reach the failure mode; A proxy is not the property; Verification that reads its own output; A guard's scope, escape hatches, and remedies; A fix lands in one of two callers that share a harness; Restore the bug and prove the guard fires; A shared working tree, and what generators leave in it; A wrapper's exit is not the work; Zero-length, empty, and unset are three different things; The probe is broken before the world is; Written data outlives the fix; Serialization loses meaning silently; One fact derived twice). 24 other headings not read.
- `code-check-r.md`: Read-back shape must match write-back shape; CSV whitespace: `trim_ws` and `strip.white` do not do what the name suggests; `match()` treats NA as a matchable VALUE; `$` on a list partial-matches; Inside a dplyr verb, a column named like a local variable wins; A dot-prefixed column name can be swallowed by the verb's own formal; `paste()` with a zero-length argument returns length ONE; `nzchar(NA)` is TRUE; `expect_message(expr, regexp)` checks only the FIRST condition; testthat counts an uncaught error under `error`, not `failed`; Tests that silently do not run; `tryCatch(warning = )` DISCARDS the value. 122 not read.
- `code-check-shell.md`: none (the diff has no shell). 75 not read.
- `code-check-spatial.md`: none (no spatial code). 99 not read.

index, diff and changed files read from file.

## Method

- Worktrees of HEAD (e32a322) and origin/main (a450e53) under the session scratchpad; removed afterwards.
- The round 4 harness (r4h scenarios, step.R, show.R) re-run on copies, plus three new scenarios: `rep_oneline_wrapped_yn`, `rep_oneline_wrapped_yy` and `rep_oneline_wrapped_ctx`. Each has one sentence in one section, once as a one-line paragraph and once hard-wrapped, cited to the same key. r4n/new.R re-run on branch-written audits: all six scenarios kept their verdicts, with no warning.
- `devtools::test(filter = "audit|rmd|review|score|sentence")` on the branch copy: 0 failed, 0 errors.

## Enumeration

Every site in `crd_aud_upd()` (R/audit.R) where an existing row is assigned to a merged row:

| site (file:line) | property holds? | evidence |
|---|---|---|
| R/audit.R:183-188 `left_join` (implicit assignment of every manual column on an exact `(section, citation_key, paraphrase)` match) and :193 `used <- merged$.row[...]` | **No, in migrate mode, for a joined row whose paraphrase exactly equals one old row while its other legacy lines have old rows of their own.** Holds everywhere else: in non-migrate mode, and for unjoined rows, it is one row in, one row out, as on main. | `rep_oneline_wrapped_yn`: old rows were P `yes` (from the one-line copy) and `gravel decline [@k].` `no` (the wrapped copy's key line). Main keeps both rows. The branch writes one row, `yes`, with no warning, and the `no` row is gone. The `_ctx` variant does the same to a `corrected` verdict, and the `_yy` variant drops the second row's notes. That row is dropped while main keeps it, so it fits none of (a), (b) or (c). See Finding 1. |
| R/audit.R:244-245 `line_row[[m]][j] <-` / `used <- c(used, ...)` (both migration passes) | Yes | `same_claim(i)` excludes `used`, and `used` grows at once, so each old row goes to exactly one line of one migrating row. Every row taken here is in `found` and absorbed at :262, so none is taken and then forgotten. The exact pass runs over all migrating rows before any fuzzy match (`one_edit_*`, `steal_*` and `cross_steal` behave as designed). |
| R/audit.R:266-271 `merged$verified/quote/page_or_section/candidate_quotes[i] <-` | Yes | A verdict is carried only when `!anyNA(line_row[[m]])` holds, every absorbed row is human, and there is one distinct verdict, which is (a). Otherwise `any(human)` adds `section: key` to the warning and the row stays unreviewed, which is (b) (`unchanged_yn`, `unchanged_ya`, `one_edit_yn`, `all_edit_yn`, `line_added`, `reworded_fail`, `rewrap*`, `steal_na`, `repeated`). |
| R/audit.R:276 `notes`, :280 `claim_type`, :283 `.old_group`, :284 `.row` | Yes | These carry no verdict. Notes are joined from every absorbed row. `.row` is set, but migrating rows are excluded from the fallback by `setdiff()`, so nothing reads it again. |
| R/audit.R:320 `merged[[col]][i] <- cand[[col]][best]` and :323 `used <- c(used, cand$.row[best])` | Yes | One candidate goes to one new row, and each old row is used once: (a) with a single absorbed row. Migrating rows are excluded, so no fragment's verdict reaches a joined row (`general_fb` and `reworded_both_fail` leave the row unreviewed, and main drops the same rows). In non-migrate mode this is main's rule plus use-once. |

Dropped protected rows in the harness are all (c): `line_deleted`, `reworded_both_fail`, `rewrap_merge`, `general_fb`, `key_moved` and `key_moved_rewrapped_same` drop exactly the rows main drops.

## Findings

- **[severity: bug]** R/audit.R:217 (with :183-193). `mig_rows` takes only joined rows that the exact join missed (`is.na(merged$.row) & joined`). In an audit older cred wrote, a joined row whose new paraphrase exactly equals one old row's paraphrase skips the line passes. It then keeps that one row's verdict, and the old rows of its other legacy lines are neither absorbed nor named in a warning. They are dropped where main keeps them. This is reachable when a sentence appears in one section as a one-line paragraph and again hard-wrapped, cited to the same key. `.aud_scan()` folds both into one row whose `.legacy` is `c(P, <wrapped key line>)`, and P exact-joins the one-line copy's old row. Measured: old rows `yes` (P) and `no` (wrapped line) give main both rows, and the branch one row `yes` with no warning. `corrected` is lost the same way, behind an `auto`. This is round 3's mechanism again, at the one join the round 4 fix left out: the verdict is decided over the row the exact join happened to find, not over every row the joined row absorbs. The existing test ("weighs both paragraphs of a sentence repeated in one section") covers only two wrapped copies, which both miss the exact join. One way to fix it: in migrate mode, run every joined row through the line passes, and count the row the exact join found as an absorbed row (pre-seed its legacy element `P`, which `used` would otherwise hide). Then clear the manual columns the join carried before the carry decision.
  - **Rule:** `code-check.md`, "A proxy is not the property": `is.na(merged$.row)` stands in for "this row absorbs no old line rows". Also "A fixture that cannot reach the failure mode": the repeated-sentence fixture cannot reach the exact-join path.

No defect found inside the round 4 fix itself (the `claim_group` gate, the two-pass matching, the fallback exclusion):

- **The `claim_group` gate.** Every CSV writer in R/ (audit.R:60, :338, :615, :773, :883, :1140; review.R:186) reads the whole CSV and writes every column back. Nothing outside `crd_aud_write()` and `crd_aud_upd()` adds `claim_group`. So the column's absence identifies an audit older cred wrote unless a person deletes it, and r4n confirms branch-written audits never migrate.
- **The two passes.** Each old row is taken once. The fuzzy pass skips when `min_similarity >= 1`. `match(found, existing$.row)` has no NA on either side.

The rest of the diff since round 2 (the `.aud_scan()` legacy union and the bare `>` paragraph break) adds no defect. `abstract_check`, `claim_group` numbering and the review app are unchanged since round 2.
