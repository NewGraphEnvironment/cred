# Code-check round 2, branch 77-backlog-move-7 against origin/main (d2d29d6)

## Checklist read

- code-check.md: by heading. Read the prose (table rows skipped) of all 14 H3s under `## Mechanisms`. Of `## Rules that stand alone`, `## Security` and `## Spreadsheets and PDFs`, none were read past the index, because none names a tool or shape this diff uses.
- code-check-r.md: by heading, from the index only this round. The headings that bear on the diff are "Tests that silently do not run", "testthat counts an uncaught error under `error`, not `failed`", "`system2(stdout = TRUE)` warns on a non-zero exit instead of raising, so a `tryCatch(error =)` around it never fires", "A `data-raw/` script must load the source tree, not the installed package" and "Cross-function consistency for label/string normalization". I checked each against the diff directly. Round 1 read their full text. The remaining headings (about 130) were not read past the index.
- code-check-shell.md: by heading. None read past the index, because the diff has no shell code.
- code-check-spatial.md: by heading. None read past the index, because the diff has no spatial code.

Index, diff and changed files read from file.

## Findings

- **[severity: fragile]** R/rmd.R:243-248 (`.comment_spans()`), with R/rmd.R:15-28 (`crd_chnk_strip()`). The mask opens a comment at every `<!--` left in the text once code chunks and YAML are blanked. `crd_chnk_strip()` blanks only fences that start at column 0 with three backticks. So an `<!--` that pandoc reads as literal text still opens a comment. Examples are an escaped `\<!--`, one inside a `~~~` fenced block, and one inside a 4-space indented code block. That comment then runs to the next `-->` in the file, which can be paragraphs later, and every rendered citation in between is dropped from the audit without a warning. I probed each case on a scratch worktree at HEAD against pandoc 3.9.0.2:
  - `Write \<!-- to start a comment [@smith2020SalmonHabitat]. And <!-- real --> [@jones2019BeaverEcology].` The audit reads `jones2019BeaverEcology` only. pandoc reads both keys.
  - `~~~` / `x <- '<!--'` / `~~~` / blank / `Text [@smith2020SalmonHabitat].` / blank / `<!-- y -->`. The audit reads nothing. pandoc reads `smith2020SalmonHabitat`.
  - An indented code block holding `    <!-- example`, then a later paragraph `Text [@smith2020SalmonHabitat] here. <!-- x -->`. The audit drops `smith2020SalmonHabitat`. pandoc reads it.

  This is the same mechanism as the accepted "`<!--` in inline code" form, but it is not among the seven forms that NEWS, CLAUDE.md, the research table and the oracle test's `known` set list. So "seven forms still differ" is an incomplete count. The direction also matters. The accepted `\@`, URL and email forms make the audit read an extra key, which is loud because a spurious row appears. These forms make it miss a rendered citation silently, and the plan's gate decision rested on the claim that skipping comments "makes no silent miss". I found 0 occurrences in the measured 106 chapters, so this is rare.

  The owner can either add these forms to the known-differences list (research table, oracle `known` set, NEWS/CLAUDE.md count), or have `.comment_spans()` skip an `<!--` that is preceded by `\` or sits in a block `crd_chnk_strip()` does not blank.
  - **Rule:** code-check.md "A proxy is not the property" ; code-check.md "A guard's scope, escape hatches, and remedies"

## Checked and not flagged

- **The round-1 fix is complete.** In Quarto 1.4.553's `share/filters/main.lua`, `refType()` matches `^(%a+)%-` and lower-cases the match. `resolveRefs()` treats any id whose lower-cased type is in `valid_ref_types()` as a cross-reference. `valid_ref_types()` returns 8 theorem types (thm, lem, cor, prp, cnj, def, exm, exr), 11 categories (fig, tbl, lst, nte, wrn, cau, tip, imp, prf, rem, sol), plus eq and sec, for 21 in all. These equal `.quarto_ref_types`, and there is no `alg` type. With `ignore.case = TRUE`, `@Fig-temp`, `@FIG-x`, `@sEc-y`, `[-@tbl-…]` and `[see @fig-…]` are all skipped. Files ending `.qmd`, `.Qmd` and `.QMD` all count as Quarto. `.Rmd` and `.md` files keep every key.
- **The text describing the Quarto rule is consistent.** The `.para_keys()` comment, `.quarto_ref_types` comment and research note say "any case of the type". NEWS, README, the vignette, `?crd_cit_ext_rmd` and CLAUDE.md do not mention case, and none of them says anything the code contradicts.
- **The new tests reach the defects.** In the "every type" test, `eq-label` is exactly 8 characters, so `min_key_chars` does not make it vacuous. `Fig-temp` is 8 and `Sec-habitat` is 11, so the capitalised test fails under the pre-fix code.
- **Comment positions map correctly** in every case I probed, matching pandoc each time:
  - non-ASCII text before a comment that spans a tab-indented line;
  - a lazy blockquote continuation;
  - a nested `> >` quote;
  - `>` followed by several spaces;
  - a heading line;
  - a list item whose comment closes on its continuation line;
  - a table row;
  - an empty comment `<!---->`;
  - a comment opened at the end of one paragraph and closed after a blank line.
- **The oracle test is not tied to one pandoc version.** It also passes with RStudio's bundled pandoc 3.8.3, in a worktree with `NOT_CRAN=true`: 0 failed, no errors, 0 skipped.
- **The exclude default does not depend on the extension.** `.chapter_ext` keeps the `.Rmd` regex identical to the old one, so `.Rmd` section names and order do not move. Nothing else in `R/` assumes the `.Rmd` extension. The hook's `PATTERN` is whatever `crd_hook_install()` is given.
- **No new public text names a private host, path, client or report.** The planning file names the conventions repo only by its bare name, which is accepted.
- **Two doc imprecisions with no effect.** CLAUDE.md says the extractor goes through `.cit_keys_file()`, but it calls `.para_keys()` directly. `data-raw/citation_compare-pandoc.R` also selects `.qmd` files, where pandoc reads Quarto cross-references as `Cite`, so for a Quarto report the script would list each one as "pandoc reads, audit does not". This is a local measuring script, and the recorded measurement covered bookdown reports only.
