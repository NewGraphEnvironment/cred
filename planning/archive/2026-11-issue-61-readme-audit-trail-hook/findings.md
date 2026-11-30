# Findings — Backlog move 4: README, audit-trail vignette and pre-commit hook (#34, #17, #3) (#61)

## Issue context

**If we do it:** the README describes corpus search as well as the audit, the package is described by what it checks rather than by bookdown and `@citekey`, the audit-trail workflow is documented, and report repos can block commits that carry `no_match` rows. **If we never do:** the README undersells the package's larger half, and unsupported claims can still be committed unnoticed.

Planned from `planning/backlog.md`; waits on moves 2 and 3, whose app and status changes these documents describe and this hook relies on, and on move 5, whose PR also edits `vignettes/citation-audit.Rmd`. Run `/planning-init <this issue>`: one phase per batch, one PR. If the plan finds a batch, or one of its members, is more than one PR's work, it carries the first piece and files each other piece as its own issue naming move 4.

## Batch 9: Docs
Why here: one pkgdown build and one review copy of the pages, and #71 rewrites the README opening #34 also rewrites. Touches: `README.Rmd`, `README.md`, `DESCRIPTION`, `vignettes/citation-audit.Rmd`, a new `vignettes/audit-trail.Rmd`. Gate: none.

| issue | title |
|---|---|
| #34 | README: add corpus search; drop shipped roadmap item |
| #17 | Add audit trail vignette |
| #71 | Describe cred by what it checks, not by bookdown and @citekey |

## Batch 10: Pre-commit hook
Why here: it blocks on the statuses batch 5 may redefine. Touches: `inst/hooks/`, `R/hook.R`, `tests/testthat/test-hook.R`. Gate: the default audit CSV path, and blocking only on newly staged `no_match` rows.

| issue | title |
|---|---|
| #3 | Add git pre-commit hook for citation audit (crd_hook_install) |

## Quarto probe (#71), 2026-11-30

Two `.qmd` chapters (`0100-intro.qmd`, `0200-beaver.qmd`) audited with
`crd_aud_write(pattern = "[.]qmd$")` on the branch at `cda21bc`. Script:
`qmd_probe.R` in the session scratchpad (not kept). 7 rows, two defects:

- **Quarto cross-references are read as citation keys.** `See @sec-habitat.` gave a row with
  `citation_key = "sec-habitat"`, and `As @fig-temp shows, ...` a row for `fig-temp` in the claim
  group of the real citations. Quarto writes every cross-reference as `@<type>-<label>`, which
  cred's key matcher cannot tell from a pandoc citation; bookdown's `\@ref(fig:x)` does not collide.
- **Chapter order assumes `.Rmd`.** `.chapter_order()` (`R/audit.R:1550`) parses the number from
  `^([0-9]+)-.*\.Rmd$`, so a `.qmd` gives `NA` with a coercion warning, and `0200` sorted before `0100`.

What did work: a callout div's sentence, `#|` chunk options (no row), and a figure caption inside
a chunk (no row, as for Rmd chunks).

Verdict: Quarto is left out of every sentence, as #71 directs. Filed as #73.

## Tracing a verdict: `git log -G`, not `-S` (2026-11-30)

The plan said `git log -p -S'<phrase>'`. `-S` lists commits where the number of occurrences of the
phrase changed, so a claim's phrase finds only the commit that added its row. A verdict change
rewrites the row's whole line, which `-G` (diff lines matching) catches. Measured in the
audit-trail vignette's temp repo: `-G'Pacific Salmon Treaty'` lists both the first-audit commit and
the review commit.

## README claims checked against code (2026-11-30)

- `crd_store_connect()` on a local `.duckdb` path with `verify = TRUE` still reads the manifest from
  `cred.store_source` (`R/store.R:605`), so the README's local example passes `verify = FALSE`.
- `crd_search()` always returns a page *range* (widened where a page was not located), so the
  README says "the range of pages it can lie on".
- The live site's `CLAUDE.html` answers 404: the shared pkgdown workflow strips it; a local
  `build_site()` does include it.

## Errors Encountered

| Error | Resolution |
|-------|------------|
| End-to-end hook test failed only under `R CMD check`: the hook printed "this R has no cred with crd_hook_check()" though the test's gate found the installed copy | R CMD check puts `cred.Rcheck/R_check_bin` first on `PATH`, holding an `Rscript` that refuses to run unqualified ("'Rscript' should not be used without a path"), and callr sets library paths in a profile a child does not read. The test now puts `R.home("bin")` first on `PATH` and passes `.libPaths()` as `R_LIBS`. A test-environment artefact: in a report repo `Rscript` is the user's own. |

## README and DESCRIPTION claims, each against its code (2026-11-30, branch at bab962c)

| Claim | Code path | Verdict |
|---|---|---|
| finds the cited source, locates the best-matching passage, puts it beside the claim | `crd_aud_verify_all()` → `crd_zot_src_lookup()` → `crd_aud_fill_src()` (quote, candidates); `crd_aud_review()` | holds |
| the example's first claim is `auto`, the second `no_match` | README chunk, run by `build_readme()` | holds (real output) |
| store holds the full text of every PDF in a Zotero collection | `crd_store_build()` ingests every live PDF of the collection's direct members (CLAUDE.md, Zotero integration) | holds; docx not ingested, and the sentence says PDF |
| searchable by meaning and by words | `crd_search(method = "hybrid")`: VSS + BM25 | holds |
| each passage carries its citation key and the range of pages it can lie on | `crd_search()` columns `citation_key`, `page`, `page_end` (`NA` for a store built before pages were recorded, or a non-PDF) | holds for a current store; the NA case left to `?crd_search` |
| local store opened with `verify = FALSE` | `crd_store_connect()` reads the manifest whenever `verify = TRUE` (`R/store.R:605`) | holds |
| `crd_store_update()` reads only new or changed files | `crd_store_update()` hands ragnar only origins it does not hold (CLAUDE.md, store update) | holds; it also drops removed ones |
| `crd_store_check()`: trashed, removed or edited | statuses trashed, missing, changed, attachment_gone | holds |
| connect checks md5 and the embedder's vector width | `.crd_check_store_embedding()` probes width only | holds (reworded from "answers as it did", review A1) |
| a reworded sentence takes its review by similarity between single claims; others named in a warning | `crd_aud_upd()` fuzzy pass (CLAUDE.md, `crd_aud_upd()` bullet) | holds |
| hook stops a commit adding a `no_match` claim; runs the update when a chapter is staged | `crd_hook_check()`; tests in `test-hook.R` | holds; "adding" means new to `no_match` against HEAD |
| reads pandoc citation keys in R Markdown, including bookdown; chapter files by `pattern` | `.sent_cites()`; `crd_aud_write(pattern = )` | holds; Quarto left out (#73) |
