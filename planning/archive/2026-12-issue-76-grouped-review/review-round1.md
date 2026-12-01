# Code check, round 1: branch 76-backlog-move-6-grouped-review-63-64

## Checklist read

- code-check.md: the prose of every H3 under `## Mechanisms` (table rows skipped); no headings under `## Rules that stand alone`, Security or Spreadsheets apply to this diff.
- code-check-r.md, by heading: "`$` on a list partial-matches, so a longer sibling key answers for a missing one"; "`match()` treats NA as a matchable VALUE, so two unknowns join to each other"; "`data.frame()` recycles a scalar against a zero-length column"; "`ifelse()` with an all-NA test returns a logical vector, whatever `yes` and `no` are"; "`nzchar(NA)` is TRUE — non-empty checks silently pass NA"; "Shiny serves a dependency's whole `src`". The remaining headings in this file (about 150) were not read, since nothing in the diff uses their tools.
- code-check-shell.md: no headings read (the diff has no shell code).
- code-check-spatial.md: no headings read (the diff has no spatial code).

Checks run: `test-review.R` and `test-score.R` (59 tests, 0 failed, 0 errors, 0 skipped); `lintr::lint()` on the four changed R files (0 lints); a `testServer` probe of Update claim followed by Reload and re-apply against a file another session rewrote (verdict over a changed quote skipped, notes and the human verdict re-applied, `unsaved` TRUE), all as documented; DT 0.34.0's handling of `selected = NA` (it serialises to `null`, which `initSel()` reads as no selection, so a selected claim that a filter hides does not error).

## Findings

- **[severity: fragile]** R/review.R:668-675 (the `mark_all` observer), with `output$claim_detail` at R/review.R:605-676 — **Mark all** throws away whatever the reviewer has typed into the cards but not yet applied. `claim_detail` depends on `dat()` through `claim_rows()`, so when `set_cells()` writes the verdicts the whole card list renders again from `dat()`. Each `card_notes_<id>` and `card_verified_<id>` goes back to the stored value. Here is one workflow that runs into it. A reviewer types a note on one card, then clicks Mark all `yes` to set every source, then clicks **Update claim** to apply the note. The note is already gone: the card shows the stored (empty) note, and Update claim writes nothing for it. Nothing warns about this. Before this branch, the only actions that changed `dat()` while an input was on screen were the one that applied that input (Update row) and Reload, which asks first. Mark all is the first action that rebuilds inputs it does not apply. Save does the same when the CSV has a `group_flag` column, because `do_save()` now calls `dat(d)`.
  - **Rule:** none

## Notes (not findings)

- Before this branch, the filter observer (R/review.R:335-347) called `updateSelectInput()` for `f_key` and `f_section` with `choices` and no `selected`. In shiny 1.14.0, the select binding (`shiny.js`, `receiveMessage`) does `$el.empty().append(data.options)` and sends no value, so the browser selects the first option, "all". Read from the source this way, every change to `dat()` sets the Citation key and Section filters back to "all". This was not checked in a browser. The branch keeps `f_group` (it passes `selected = isolate(input$f_group)`) but adds new things that change `dat()`: Mark all, Update claim, Reload and re-apply, and Save whenever the CSV has `group_flag`. So the reset now happens more often. It is a usability problem, not data loss, and the mechanism was already there before the branch.
- The roxygen for `crd_aud_review()` says an edit is kept off "when the row now quotes another passage". `.review_reapply()` makes that check only for `verified` edits; a `notes` edit goes back whatever the quote says. The code matches its own comment, so only the help text is wider than the code.

index, diff and changed files read from file
