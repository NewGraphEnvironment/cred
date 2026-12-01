# Code-check round 4 (closing enumeration): branch 76 (#63, #64)

## Checklist read

- code-check.md: the prose of every H3 under `## Mechanisms` (14 headings), table rows skipped. Read in full: "A guard that fails toward pass", "Zero-length, empty, and unset are three different things", "One fact derived twice". Read for their opening prose: "Restore the bug and prove the guard fires", "A fixture that cannot reach the failure mode", "A proxy is not the property". The other eight were read from the index line and opening prose only. No `## Rules that stand alone` heading names a pattern this diff uses.
- code-check-r.md, by heading: "`nzchar(NA)` is TRUE — non-empty checks silently pass NA", "`match()` treats NA as a matchable VALUE, so two unknowns join to each other", "`ifelse()` with an all-NA test returns a logical vector, whatever `yes` and `no` are", "`$` on a list partial-matches, so a longer sibling key answers for a missing one", "`paste()` with a zero-length argument returns length ONE, not zero", and "Shiny serves a dependency's whole `src`" (not applicable). About 165 headings were not read, because none names a tool or shape this diff uses.
- code-check-shell.md, code-check-spatial.md: no heading names a tool this diff uses; none read.

## Method

- The set was taken by grep over R/review.R at HEAD db95e29: every input constructor, every `input$`/`input[[` read, and every call to `dat(`, `edits(`, `unsaved(` or `sel_claim(`.
- The shiny 1.14.0 select binding (`www/shared/shiny.js`, selectInputBinding `subscribe` and `_selectize`) and `shiny::selectInput()` were read for how the browser reports an empty value.
- The round-3 guards were tested by restoring the defect: `git worktree add --detach` at 8b148a1 (before db95e29), then HEAD's test-review.R run against that tree. Three tests fail there: "a verdict outside the list stays the dropdown's value", "a card shows a hand-edited verdict as selected" and "a cleared Mark all box changes nothing". At HEAD all 39 pass with 0 errors.

## Enumeration (item — line — sound / not sound, why)

### (a) Inputs created

- `view` radioButtons — 117 — sound. Static, it has no server read, and only the conditionalPanels use it.
- `f_status` select — 127 — sound for this branch. Its choices are fixed and contain no `""`, so shiny marks it `nonempty` and the binding never sends `""` (shiny.js `subscribe`). Zero rows on a blank value predates the branch (accepted).
- `f_key`, `f_section`, `f_group` selects — 133/137/141, updated at 344–353 — sound.
  - Redraw: `.review_keep_choice()` keeps a value that is still a choice.
  - Outside the choices: a value a reload removed becomes `"all"`, and NULL, `""` and NA fall to `"all"` (962–964).
  - Read side: `on()` together with the NA-guarded `as.integer` (373–380).
- `hide_done` checkbox — 146 — sound. A logical that is always sent.
- `f_paraphrase`, `f_quote` text — 152/156 — sound. No renderUI recreates them, `f_clear` resets both, and `trimws` with `nzchar` covers `""`.
- `edit_verified` select — 558 — sound.
  - Choices come from `.review_verdict_choices(row$verified)`, so a value outside the list is the first option and selected. An NA verdict selects `""`, the `(NA)` choice.
  - Update row redrawing it predates the branch (accepted).
- `edit_notes` textarea — 564 — sound. Redraw is the accepted cross-view case, and `""` becomes NA through `set_cells`.
- `card_verified_<row_id>` select — 654 — sound.
  - The row-3 fix holds: the card shows and sends its own verdict even when it is outside the list. The restored-defect run fails "a card shows a hand-edited verdict as selected".
  - `""` is the `(NA)` choice; the select is not `nonempty` because `""` is among its choices. Clearing it is therefore an explicit NA, the same as `edit_verified`.
- `card_notes_<row_id>` textarea — 660 — sound.
  - Mark all applies these before it redraws (727–730), and Update claim applies them too.
  - Save does not set `dat()`.
  - A stale input left by a removed card is never read: both observers read only the ids of `claim_rows()`, which are the cards currently drawn.
- `mark_all_status` select — 678 — sound.
  - Its choices are fixed human verdicts. The guard at 723 returns on `""`, NULL or anything outside the set; the restored-defect run fails "a cleared Mark all box changes nothing".
  - In shiny 1.14 the select is `nonempty`, so the browser does not send `""` anyway, and the guard is a second layer. Its reset to `yes` on redraw is visible (R3).
- Action buttons `save_btn`, `reload_btn`, `f_clear`, `update_row`, `mark_all`, `update_claim` and the modal buttons `modal_cancel`, `reload_reapply`, `reload_confirm`, `save_confirm` — sound.
  - A recreated modal button starts at 0, which `observeEvent` treats as no event.
  - `reload_reapply` is offered only when `unsaved()`.

### (b) Input reads in the server

- `input$f_key`/`f_section`/`f_group` inside `isolate` (345/348/353) — sound. Isolating them means the observer does not loop on its own update.
- `input$f_status`, `hide_done`, `f_paraphrase`, `f_quote` (365–396) — sound. A NULL here predates the branch, and the browser always sends these.
- `input$tbl_rows_selected` (482) — sound for this branch. An index into `filtered()` can point at another row for a moment after a redraw. That predates the branch, and nothing is written from it unless Update row is clicked inside that moment.
- `input$claims_tbl_rows_selected` (584–587) — sound. NULL is ignored, and `integer(0)` gives `s = NA`, which is guarded. `s` is resolved against `claims()`, the same frame the table was drawn from, and the redraw re-selects by `match(sel_claim, claim_group)`, so it is one identity.
- `input$mark_all_status` (723, 732) — sound (see a).
- `input[[card_notes_<id>]]` (728, 745) and `input[[card_verified_<id>]]` (744) — sound. NULL is skipped. The ids come from `claim_rows()`, the same rows the cards were drawn from.
- `input$edit_verified`, `input$edit_notes` (769–770) — sound. They are created in the same renderUI as `update_row`, so both are bound whenever that button can be clicked.
- `input$reload_*`, `modal_cancel`, `save_*` — sound.

### (c) Writers and readers of `dat`, `edits`, `unsaved`, `sel_claim`

- `do_reload(reapply = FALSE)` (243–245) — sound. `dat`, `edits` and `unsaved` are reset together.
- `do_reload(reapply = TRUE)` (248–252) — sound.
  - All three values come from one `.review_reapply()` result.
  - An applied edit is rebased on the disk value and the quote it was applied over (949–950), so a later `set_cells` and a later re-apply agree on what it was made over.
  - `skipped()` is written and never read (accepted).
- `do_save` (277–289) — sound. `group_flag` is recomputed with `.audit_claims()`, as `crd_aud_score()` (audit.R:1096) and `.review_live_flag` (969) do, and written to the file only. `dat()` is not set, so no card is redrawn.
- The filter observer (340) — sound (see a).
- `filtered()` (364, 400), `output$progress` (405), `output$tbl` live flag (438), `sel_row` (486), and the detail group panel (509–510) — sound. The live flag uses `.audit_claims()` through `.review_live_flag`, and the group panel using `claim_group` only predates the branch (accepted).
- `claims()` (580), the head flag in `claim_detail` (629) and `claim_rows()` (611–615) — sound. Each identifies a claim by `claim_group`, the claim view requires that column, and where it exists `.audit_claims()` returns the same vector. So the table's flag, the cards' head flag, Save's flag and the score's flag come from one rule over the same rows.
- `sel_claim` written at 587 and read at 597 and 611 — sound. It is stored as an integer from `.review_claims()`, so an unchanged selection does not invalidate. Cards stay on their claim when a filter or a Mark all hides it.
- `set_cells` (691–717) — sound.
  - It reads the log through `isolate` and writes it once per call. Calls in one observer chain see each other, because `reactiveVal` updates at once.
  - A cell set back to its base leaves the log.
  - The key it uses, `(section, citation_key, paraphrase)`, is the one `.review_reapply` uses, compared through `.same_value` in both.
- Mark all (720–734) — sound.
  - The guard comes before any write, and notes are applied before verdicts.
  - `%in% rows$row_id` would reach rows outside the claim only with NA or duplicate `row_id`s. `crd_aud_write()` and `crd_aud_upd()` always assign `seq_len` (audit.R:112, taken from the fresh scan at 226–227), so that needs a hand edit (accepted).
- Update claim (738–750) — sound. The length-1 `idx` check and the NULL skips hold. With the row-3 fix, an untouched card sends the value it holds, and `set_cells` logs nothing for it.
- Update row (757–773) — sound for this branch. The fallback for an audit without `row_id` predates the branch (accepted).
- `unsaved()` read in `ask` (297), `reload_btn` (323) and `save_msg` (413) — sound.

### Axis-over check of the round-3 fixes

- `.review_verdict_choices`:
  - NA gives the standard list, with `""` selected.
  - A value outside the list is prepended with its own label.
  - A literal `"(NA)"` in the CSV gives two `(NA)` labels with distinct values, and the stored value is still sent.
  - The same helper serves the card and the row detail, so the two cannot diverge.
- The Mark all guard: `isTRUE(x %in% set)` is FALSE for NULL (`logical(0)`), for `""` and for NA. No write happens before it.
- Cross-view redraw: accepted and documented (review.R:29–31).
- Textareas: the HTML parser drops a single leading newline from a `<textarea>`'s content. A note that begins with a newline is therefore sent without it, and Update claim rewrites it on a sibling card. The change is whitespace only, and readr already folds CR LF on read. It loses no data, so it is not a finding.

## Clean

No issues found. Each input, input read and state writer above is sound against the three forms (a redraw of unapplied text; a value outside the choices or `""`/NULL; one fact derived twice), or falls in the accepted list. The three round-3 fixes hold, and each one's test fails when its defect is restored.

index, diff and changed files read from file
