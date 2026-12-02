# Task: Backlog move 7: citation extraction and store connect doc (#72, #73, #74) (#77)

**If we do it:** the audit finds exactly the citations pandoc renders, measured on real chapters, Quarto documents audit correctly, and `?crd_store_connect` stops saying pushing is out of scope. **If we never do:** the regex's disagreements with pandoc stay unmeasured, Quarto cross-references keep producing false rows, and the help page keeps misleading.

## Context

Move 7 is the last open move in `planning/backlog.md`. Move 6 (#76), which it waited on, merged in PR #79. The move covers three issues:

- **#72** asks whether the audit's citation regex (`@([A-Za-z][A-Za-z0-9_:./-]+)` in `.cit_ext_rmd()`, `R/rmd.R`) reads the same keys pandoc renders. It has never been measured.
- **#73**: Quarto cross-references (`@sec-x`, `@fig-x`) become citation rows, and `.chapter_order()` / `.section_name()` (`R/audit.R:1608-1614`) assume `.Rmd`.
- **#74**: `?crd_store_connect` (`R/store.R:528-530`) says pushing a store is out of scope, but `crd_store_push()` has existed since v0.3.0.

The outcome is one PR. The audit stops making rows for citations pandoc does not render (HTML comments, and Quarto cross-references in `.qmd`). Quarto chapters order and name correctly, and Quarto is documented as supported. The help page stops misleading. The #72 measurement is recorded in `research/`.

### What the plan-mode probe measured (#72)

The probe ran in the scratchpad and will be committed as `data-raw/`. It compared the regex (code chunks stripped, YAML stripped, trailing punctuation cut, keys of 8+ characters) with pandoc 3.9's `Cite` elements (`pandoc --from markdown+autolink_bare_uris+tex_math_single_backslash --to json` on the chunk-stripped file), file by file, as multisets of keys.

- 5 real bookdown reports, 106 chapter files. Regex 483 keys, pandoc 479. All 4 disagreements are one class: **citations inside an HTML comment `<!-- ... -->`**, which only the regex reads (2 keys × 2 files).
- On the first two reports alone (295 keys) the two extractors agree exactly.
- Synthetic forms where they disagree: emails (`a.b@example.org`), URLs, the `\@` escape, plain inline code, `@{braced}` keys, keys under 8 characters (rendered by pandoc, dropped by `min_key_chars`). Each of these occurs 0 times in the 106 real chapters.
- Forms where they agree: `[-@key]`, locators (`p. 4`, `ch. 2`), prefixes and suffixes, a key with an internal `.`, a trailing `:`, `@handle` (pandoc reads it as a citation too), and bookdown `\@ref()` (neither reads it).
- Quarto's `@sec-x` is a `Cite` to pandoc as well. Quarto's own filter turns it into a cross-reference, so #73's skip is a Quarto rule, not a pandoc one.

## Decided at the gate

- **Extraction (owner, 2026-12-01): narrow for HTML comments only, and note the rest.** Citations inside an HTML comment are skipped. That is the one disagreement measured on real chapters, and such a citation is never rendered, so skipping it makes no silent miss. The six unmeasured synthetic forms are recorded in `research/citation-extraction.md` as known, to be built when a document needs them. There is no pandoc dependency in the audit. pandoc is the test oracle only, skipped where absent.
- **Quarto cross-references (owner, 2026-12-01): the full reserved prefix list, `.qmd` only.** Skip keys starting `<prefix>-` for Quarto's reserved crossref types (sec, fig, tbl, eq, lst, thm, lem, cor, prp, cnj, def, exm, exr, sol, rem, alg, and the callouts tip, nte, wrn, imp, cau; checked against the installed Quarto's own resources while building). This applies only when the file is `.qmd`, so `.Rmd` audits keep every row they hold today.
- **Mechanism (decided in the plan): mask, do not delete.** A key whose position falls inside a comment gives no row. The paragraph's text, and so every other row's paraphrase, stays as written. Deleting the comment text would change the paraphrase of rendered citations sharing the paragraph, and `crd_aud_upd()`'s exact join would lose their reviews. A comment spanning several lines is masked across them, and the lines are not blanked (blank lines would split the paragraph).
- **`.sent_cites()` unchanged (decided in the plan).** It classifies the texts older creds wrote, by the rule that wrote them (the comment above `.cit_ext_rmd()`). The new rules apply only to which keys `.cit_ext_rmd()` emits. A line holding a rendered and a commented citation of one key may read as "multi" in `line_multi()`. That adds an ancestor text that is only ever matched exactly, so it is harmless and is recorded in findings.
- **Rows that change downstream:** a commented-out citation's row disappears from a report's audit at its next `crd_aud_upd()`. A reviewed one goes by the existing rule (a review whose text is gone is dropped). The NEWS bullet says so.

## Phase 1: Batch 13a — measure the regex against pandoc, skip HTML comments (#72)

- [x] Before building: `bash "$T/skills/_shared/members_check.sh" <origin> 77 <branch> --batch 13` (T from `soul_published_tree`). On a non-zero exit or any line but `FREE`, build nothing of this batch: write the line under `## Open decisions` and stop
- [x] `data-raw/citation_compare-pandoc.R`: the probe, taking report directories as arguments (no paths in the file), printing per-key disagreements by pattern
- [x] Tests first in `tests/testthat/test-rmd.R`: a key in a one-line comment gives no row; a comment spanning lines; a commented-out paragraph; a rendered key in the same paragraph as a commented one keeps its row, and its paraphrase includes the comment text unchanged; `crd_chnk_strip()` behaviour untouched
- [x] A pandoc-oracle test (`skip_if(!nzchar(Sys.which("pandoc")))`) over a synthetic fixture: the regex and pandoc agree on the forms handled. The known disagreements (the six forms) are asserted as exactly that set, so a change in either is noticed
- [x] Implement the comment mask in `R/rmd.R` (`.cit_ext_rmd()`, a small helper beside `.yaml_strip()`), and document it in `crd_cit_ext_rmd()`'s roxygen
- [x] `research/citation-extraction.md` (header: Verified, Issues #72 #73, Produced by `data-raw/citation_compare-pandoc.R`): the measurement in aggregate (no report named), the comment class, the agreeing forms, the six unmeasured forms with what each does today, and the decision. Add a row to `research/README.md`

## Phase 2: Batch 13b — Quarto documents (#73)

- [x] Tests first: in `.qmd`, `See @sec-habitat.` gives no row, and `As @fig-temp shows ... [@doe2021NoFile]` gives only the real key, with no `fig-temp` in its claim group; the same text in `.Rmd` keeps `sec-habitat` (rows unchanged); a real key like `figueroa2020Habitat` in `.qmd` is kept; `.chapter_order()` and `.section_name()` on `0100-habitat.qmd` give `100` and `habitat`, with no warning
- [x] Confirm the prefix list against the installed Quarto's crossref resources; record it in `research/citation-extraction.md`
- [x] Implement: a prefix skip in `.cit_ext_rmd()` keyed on the file extension, and `.chapter_order()` / `.section_name()` stripping any extension (`R/audit.R`)
- [x] An end-to-end `crd_aud_write(pattern = "[.]qmd$")` test on two toy `.qmd` chapters (order and rows)

## Phase 3: Batch 14 — store connect doc (#74)

- [x] Before building: `members_check.sh ... --batch 14`, as in Phase 1
- [x] Replace the sentence at `R/store.R:528-530` with a pointer to `crd_store_push()`; `devtools::document()`; grep R/, man/, vignettes/, README.Rmd and CLAUDE.md for other copies (plan-mode grep: none outside `R/store.R` and its `.Rd`)

## Phase 4: Docs and release prep

- [x] README.Rmd (line 154) and `vignettes/citation-audit.Rmd` (line 35): Quarto supported, with `pattern = "^[0-9]{4}-.*\\.qmd$"`; say citations in HTML comments are not audited; re-knit README.md
- [x] `crd_aud_write()` / `crd_aud_upd()` `pattern` roxygen mention `.qmd`
- [x] NEWS bullet under the development heading (comment skip, Quarto support, rows that change at the next update); `Bump: minor` goes in the PR body
- [x] CLAUDE.md "Paragraphs, not lines" bullet: the comment mask and the Quarto skip, and point to `research/citation-extraction.md`

## Validation

- [x] Tests pass (`devtools::test()`, error grep)
- [x] `lintr::lint_package()` 0 lints; `devtools::document()`; `pkgdown::check_pkgdown()`
- [x] `devtools::check()` clean (0 errors, 0 warnings; the 3 NOTEs are on main)
- [x] Re-run `data-raw/citation_compare-pandoc.R` on the five reports after the change: 0 disagreements
- [x] `/code-check branch` (three-round floor)
- [x] PWF checkboxes match landed work
- [ ] `/planning-archive`, then `/gh-pr-push` with `Closes #72`, `Closes #73`, `Closes #74`, `Closes #77`, `Bump: minor`

