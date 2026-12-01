# Code-check round 2 (#76)

## Checklist read

- code-check.md: the prose of all 14 H3s under `## Mechanisms`, without the table rows. No other sections.
- code-check-r.md, read by heading. 10 sections read: "`match()` treats NA as a matchable VALUE", "`data.frame()` recycles a scalar against a zero-length column", "`ifelse()` with an all-NA test returns a logical vector", "Read-back shape must match write-back shape", "CSV whitespace: `trim_ws` and `strip.white`", "`$` on a list partial-matches", "A database driver's value is not a base R type", "`expect_message(expr, regexp)` checks only the FIRST condition", "testthat counts an uncaught error under `error`, not `failed`", "`nzchar(NA)` is TRUE". The rest (about 140) were not read.
- code-check-shell.md: no headings read. The diff has no shell code.
- code-check-spatial.md: no headings read. The diff has no spatial code.

## Findings

- **[severity: bug]** R/review.R:374-376 (with the observer at 336-351): if the Claim filter holds `""`, every row in the table turns into an all-NA row. In that case `as.integer("")` is `NA`, so `!is.na(d$claim_group) & d$claim_group == NA` is `NA` on every row that has a claim_group. A tibble indexed by a logical `NA` returns NA-filled rows.
  - **Reproduced:** in `testServer`, with `f_group = ""` and all other filters at "all", `filtered()` returned 5 rows whose `row_id`, `claim_group`, `citation_key` and `verified` were all `NA`. Selecting one gives `sel_row()` an NA row, the detail panel draws it, and `claims()` comes back empty.
  - **How the filter gets `""`:**
    - Commit 0782cb8's fix makes it reachable. The observer now passes `selected = isolate(input$f_group)` even when that claim is no longer among the new choices. Shiny's select binding rebuilds the options and then calls `selectize.setValue(<missing>)`. That clears the item and adds nothing, and `updateOriginalInput` then writes `<option value="" selected>`. I read this in the installed shiny 1.14.0 `shiny.js` and its bundled `selectize.min.js`. So a reviewer filtering on claim N who reloads a CSV in which claim N is gone (for example, `crd_aud_upd()` dropped the sentence) gets `""`.
    - A reviewer clearing the selectize box by hand also sends `""`.
  - **The same fix, one axis over:** `f_key` and `f_section` keep a vanished value the same way and turn `""`. Their `==` comparison yields an empty table rather than NA rows, with the dropdown showing blank. Before 0782cb8 they reset to "all".
  - **Fix:** keep the selection only while it is still a choice, e.g. `sel <- isolate(input$f_group); selected = if (isTRUE(sel %in% choices)) sel else "all"`, and the same for key and section. Also treat a blank or non-numeric `f_group` as "all" in `filtered()`.
  - **Rule:** code-check.md "Zero-length, empty, and unset are three different things"

- **[severity: fragile]** R/review.R:431-434: the row table shows a stored `group_flag` that goes stale on audits with no `claim_group` column. The live recomputation only runs `if ("claim_group" %in% names(d))`. `crd_aud_score()` and Save get each row's claim from `.audit_claims()`, which falls back to (section, paraphrase), so `crd_aud_score()` does write `group_flag` on such an audit (the test-score.R case "counts claims by section and paraphrase without claim_group").
  - **Effect:** in the app, `show_cols` then shows `dat()$group_flag` as it was loaded. Since 0782cb8, Save writes the refreshed flag to the file only, so even after a Save the table keeps showing the old value. For example, it still reads `mixed` after Mark all set every source to `yes`. The file is correct; the screen disagrees with it.
  - **Scope:** this only affects an older audit (no `claim_group`) scored by this version and not yet run through `crd_aud_upd()`.
  - **Fix:** compute the live flag with `.group_flag(.audit_claims(dat()), dat()$verified)`, as Save does.
  - **Rule:** code-check.md "One fact derived twice" ; code-check.md "A fix lands in one of two callers that share a harness"

## Checked and found sound

- **Mark all** applies each card's notes before setting verdicts. Inputs bound when a card is drawn again send their new value, because Shiny's no-resend decorator compares against the last value sent. Mark all and Update claim sit inside `claim_detail`, so they cannot be clicked while it is hidden.
- **Save no longer sets `dat()`.** The stale `dat()$group_flag` this leaves is never shown in the claim view or in the row table when `claim_group` exists, and every Save recomputes it. The no-`claim_group` case is the second finding.
- **DT selection.** DT reports `rows_selected` when a table is drawn again (datatables.js:1198), so with `ignoreNULL` a claim that leaves the list keeps its cards. `selected = NA` serialises to `null`, and DT then selects nothing.
- **`crd_aud_score()`** writes the file only when the flag moved, and returns the columns reordered. The no-op case leaves the md5 and mtime unchanged, as its test checks.
- **Rows sharing one edit key.** I probed two rows with the same (section, citation_key, paraphrase): setting one back to its starting value removes the shared log entry, and re-apply then silently drops the other row's edit. I did not report this, because `.aud_scan()` collapses rows to one per (section, citation_key, paraphrase), so only a hand-edited CSV can hold such a pair.
- **Tests:** test-review.R had 33 blocks and test-score.R 27, with 0 failures, 0 errors and 0 skips.

index, diff and changed files read from file
