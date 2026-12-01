# Code-check round 3 — branch 76 (#63, #64)

## Checklist read

- code-check.md: the prose of every H3 under `## Mechanisms`, table rows skipped. Read in full: "A guard that fails toward pass", "A fixture that cannot reach the failure mode", "A proxy is not the property", "Zero-length, empty, and unset are three different things", "One fact derived twice", "Serialization loses meaning silently"; the other eight read from the index line and opening prose only. No `## Rules that stand alone` heading names a pattern this diff uses.
- code-check-r.md, by heading: "`nzchar(NA)` is TRUE — non-empty checks silently pass NA", "`match()` treats NA as a matchable VALUE, so two unknowns join to each other", "CSV whitespace: `trim_ws` and `strip.white` do not do what the name suggests", "`ifelse()` with an all-NA test returns a logical vector, whatever `yes` and `no` are", "`data.frame()` recycles a scalar against a zero-length column", "Shiny serves a dependency's whole `src`" (checked, not applicable). About 165 headings not read: none names a tool or shape this diff uses.
- code-check-shell.md, code-check-spatial.md: no heading names a tool this diff uses (no shell, no spatial code); none read.

## Mechanism

Both earlier rounds were one assumption: **what the server holds (`dat()`, `input$x`) and what the reviewer sees and will submit from the browser are the same thing.** That fails three ways:

1. **A redraw from `dat()` replaces client state nobody submitted.** Every `renderUI`/`renderDT` that reads `dat()` reruns whenever any observer sets `dat()`, and swaps in fresh inputs built from the server's values. Round 1 (Mark all/Save dropped typed card notes) and the filter reset were this.
2. **An input cannot hold every value the server holds.** A select fills with a value only when it is one of its choices. When it is not, the browser shows (and sends) something else: the first option, or `""` once selectize is cleared. Round 2's blank claim filter was this. The two findings below are this too.
3. **One fact is worked out in two places.** A row's claim (round 2's live flag) or a row's identity (an index into `filtered()` versus `row_id`).

Round 1 fixed the triggers of (1) that sit inside the claim view. It did not fix the triggers in the *other* view, because a `conditionalPanel` only hides an output. The hidden output stays in the reactive graph, and Shiny redraws it the moment the panel is shown again.

## Enumeration (place — sound / not sound, why)

### `renderUI`/`renderDT` whose inputs a reviewer can hold unapplied

- `output$detail` (review.R:489; holds `edit_verified`, `edit_notes`). It reads `sel_row()`, which reads `dat()` and `filtered()`. **Update row** redrawing it: predates the branch, accepted. **Update claim / Mark all** (new triggers): **not sound**. The panel is hidden while they run and is redrawn when By row is shown again, so a row edit typed and not applied is lost (Finding 3). **Reload**: also drops typed text, but reload means re-read, and unsaved() never counted typed text before the branch either. Same as before.
- `output$claim_detail` (review.R:616; cards `card_verified_<id>`, `card_notes_<id>`, `mark_all_status`):
  - Update claim: sound for the cards, because it applies every card before it redraws.
  - Mark all: sound for notes, which are applied first; verdicts are overridden by design.
  - Save: sound, because it does not set `dat()`.
  - **Update row in By row: not sound.** The cards are hidden but still invalidated, and they are redrawn on return, so card notes and verdicts typed and not applied are lost (Finding 3).
  - Reload: drops typed text, the same as the row panel.
  - **`card_verified_<id>`: not sound** for a verdict outside `.review_verified_choices` (Finding 1).
  - **`mark_all_status`: not sound.** A selectize box the reviewer clears reads `""` (Finding 2). It also resets to `yes` on every redraw, including an Update claim between choosing a value and clicking Apply. That reset is visible, so it is not a separate finding.
- `output$tbl` (review.R:424): the DT selection is lost on every redraw (predates the branch, accepted). When By row is shown again after a claim-view edit, `sel_row()` reruns with the old `input$tbl_rows_selected` index against the new `filtered()`. It can show another row's detail until DT's `cleanSelectedValues` clears the selection. That is the same transient Update row already has, and nothing is written. Sound enough, and predates the branch.
- `output$claims_tbl` (review.R:588): the selection is carried in `sel_claim` and re-sent as `selected = match(...)`. Measured: a hidden claim gives `NA`, which `validateSelection` passes and which serialises to `null`. DT's `initSel(null)` gives an empty selection, and the empty `rows_selected` that follows is ignored by `observeEvent` (`ignoreNULL`), so the cards stay open. Sound. The table jumps back to page 1 on redraw; nothing is lost.
- Filter selects `f_key`, `f_section`, `f_group` (observer at review.R:342–350): each keeps its choice through `.review_keep_choice()`, and NULL, `""` and a removed value all fall to `"all"`. Sound. `f_status` has fixed choices: clearing it gives `""`, which matches zero rows. That predates the branch and loses nothing. `view` is static. Sound.

### Observers that set `dat()`

- `do_reload` with re-apply off (review.R:232): resets `edits` and `unsaved` together with `dat`. Sound.
- `do_reload` with re-apply on: `dat`, `edits` and `unsaved` come from one `.review_reapply()` result. Sound. (`skipped()` is written and never read; harmless.)
- `mark_all` (review.R:717): see Findings 2 and 3.
- `update_claim` (review.R:733): see Findings 1 and 3.
- `update_row` (review.R:752): see Finding 3 (the cards). On an audit without `row_id`, the fallback `which(...)[1L]` is `NA` when no row matches, and `set_cells(d, NA, ...)` would log an edit with an all-NA key. `row_id` has been written since Feb 2026, so only an audit older than that reaches it. Noted, not a finding.
- `do_save` (review.R:274): writes `group_flag` to the file only. Sound.

### Places a claim is identified

- `.review_claims`, `claim_rows`, `claim_detail`'s flag, the `f_group` filter and `.review_sort` use `claim_group`. The claim view and the claim filter need the column and say so. Where it exists, `.audit_claims()` returns the same thing. Sound.
- `.review_live_flag`, `do_save` and `crd_aud_score` use `.audit_claims()`. Sound and consistent.
- `.review_group_rows` and `.review_group_label` (row-detail group panel, predates the branch) use `claim_group` only. On an audit with no `claim_group`, the table's live flag can show `mixed` for a row whose detail panel shows no group. That is a display difference only, and the panel predates the branch.
- `sel_claim` stores `as.integer(claim_group)`, and comparing it with a double column works. Sound.

### Places a row is identified

- The edit log and `.review_reapply` both key on `(section, citation_key, paraphrase)` through `.same_value`. They agree. Sound.
- Cards and Update claim use `row_id`, with a length-1 check. Sound.
- Mark all uses `row_id` without the length check, and `%in%` on the verdict, so a duplicate or NA `row_id` would reach rows outside the claim. That only happens in a hand-edited CSV. Accepted class.
- `sel_row`: index into `filtered()`, then `row_id`. See `output$tbl` above; predates the branch.
- `.review_live_flag`: `match(d$row_id, full$row_id)`. With no `row_id` column and with a `claim_group` or `group_flag` column, this gives `character(0)` and the `d$group_flag <-` assignment errors. That needs an audit older than `row_id` that was then scored by this branch. Not a finding.

### Input reads that can be NULL or `""`

- `f_key`, `f_section`, `f_group`: `on()` guards them, and `as.integer` is NA-guarded. Sound.
- `claims_tbl_rows_selected`: NULL is ignored, and NA and out-of-range values are guarded. Sound.
- `card_verified_*`, `card_notes_*`, `edit_*`: NULL is skipped, and `""` becomes NA through `set_cells`, which is the "(NA)" choice. Sound, apart from Finding 1.
- **`mark_all_status`: `""` becomes NA through `set_cells`. Not sound (Finding 2).**
- `f_status`, `hide_done`, `f_paraphrase`, `f_quote`: NULL would error. The browser always sends them, and this predates the branch.

## Findings

- **[severity: bug]** R/review.R:652 (card select) with R/review.R:733–746 (Update claim). **Update claim silently rewrites a sibling card's verdict to `auto` when that verdict is not one of `.review_verified_choices`.**
  - **Cause:** `selectInput(selected = r$verified)` marks no option when the value is outside the list. A hand-edited `Yes` or `YES` is one example, and `.group_flag()`'s own comment allows for "any value outside the taxonomy".
  - **What the reviewer sees:** the browser shows and sends the first option, `auto`. The card header shows the real value (`.review_verdict_label`), so the dropdown and the header disagree.
  - **What gets written:** Update claim applies every card of the claim, so editing one card's notes and clicking Update claim writes `auto` over the untouched sibling's human verdict. The edit log records it and Save writes it.
  - **Reproduced** (scratch testServer probe, giving card 1 the value the browser sends): the card HTML has no `selected` option. After Update claim, row 1 goes from `Yes` to `auto`, and the log holds `verified Yes -> auto`.
  - **What is new:** Update row has always done the same for the one row being edited. The branch extends it to rows the reviewer never touched.
  - **Fix:** add the row's own value to that card's choices when it is missing, or skip a card whose input equals the first choice while its stored value is outside the list.
  - **Rule:** code-check.md "Zero-length, empty, and unset are three different things"

- **[severity: fragile]** R/review.R:676 and R/review.R:727–728 (Mark all). **A cleared Mark all box marks every source of the claim NA.**
  - **How the box gets cleared:** a single-select selectize box can be emptied with Backspace (`deleteSelection`, single mode, shiny's `www/shared/selectize/js/selectize.js:2480`). Selectize then writes `<option value="" selected>` into the underlying select (line 2312), so `input$mark_all_status` is `""`. The filters' own `on()` was written for this case.
  - **What happens:** `set_cells()` maps `""` to `NA_character_`. "Apply to every source" then sets `verified = NA` on every row of the claim, including rows the filters hide and protected `yes`/`no`/`corrected`/`context` verdicts. Nothing on screen says this will happen.
  - **Fix:** in the Mark all observer, return unless `input$mark_all_status %in% c("yes", "no", "corrected", "context")`.
  - **Rule:** code-check.md "Zero-length, empty, and unset are three different things"

- **[severity: fragile]** R/review.R:752–770 (Update row) against R/review.R:616 (cards), and R/review.R:717/733 (Mark all, Update claim) against R/review.R:489 (row detail). **An edit in one view drops what was typed and not applied in the other.**
  - **Why:** `conditionalPanel` hides an output and keeps it in the graph. `output$claim_detail` reads `dat()` and `claim_rows()`, and `output$detail` reads `sel_row()`, which reads `dat()`. So each is invalidated by an edit made in the other view and redrawn from `dat()` when its view is shown again.
  - **Example:** type notes on three cards, switch to By row, Update a row, switch back: the card notes are gone, with no message. The reverse holds for a row edit typed and then left for By claim.
  - **Why it counts:** round 1 fixed exactly this loss for the triggers inside the claim view (Mark all, Save). These cross-view triggers are new with the claim view and were left. `unsaved()` does not count typed text, so nothing warns.
  - **Rule:** none

index, diff and changed files read from file
