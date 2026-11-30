# Task: Backlog move 4: README, audit-trail vignette and pre-commit hook (#34, #17, #3) (#61)

**If we do it:** the README describes corpus search as well as the audit, the package is described by what it checks rather than by bookdown and `@citekey`, the audit-trail workflow is documented, and report repos can block commits that carry `no_match` rows. **If we never do:** the README undersells the package's larger half, and unsupported claims can still be committed unnoticed.

## Context

Move 4 of `planning/backlog.md`; the moves it waited on (2, 3, 5) have merged. Batch 9 (docs) and
batch 10 (hook) go in one PR, branch `61-backlog-move-4-readme-audit-trail-vignet` off `origin/main`
@ `43f0d7c` (v0.14.0). All four members are free (`members_check.sh`); none has comments.

- **#34**: the README covers only the audit; corpus search (`crd_store_build()`, `crd_store_connect()`,
  `crd_search()`, `crd_store_update()`, `crd_store_check()`, `crd_store_push()`) is missing, and the
  roadmap lists shipped work (#22, #21, #9 are closed).
- **#71**: cred is described by its input (bookdown, `@citekey`) rather than by what it checks.
  DESCRIPTION's Description, the README tagline and opening, the vignette's "The problem" and the
  GitHub About text change together.
- **#17**: the CSV-as-state, git-as-history pattern is undocumented: a new `vignette("audit-trail")`.
- **#3**: nothing stops a commit carrying a `no_match` row: `crd_hook_install()` and a hook template.

## Decided at the gate

- **Owner, 2026-11-30:** the hook's default audit CSV is `qa/citation_audit.csv` (README and vignette
  convention), not the issue's `background/citation_audit.csv`.
- **Owner, 2026-11-30:** a commit is blocked only by rows that are `no_match` in the **staged** CSV and
  were not `no_match` in HEAD's copy, keyed on `(section, citation_key, paraphrase)`; with no CSV in
  HEAD every staged `no_match` row is new. A committed `no_match` and a human `no` do not block.
- Mechanism, decided here (promoted class):
  - The hook's logic lives in an exported `crd_hook_check()` that the shell hook calls, so the
    installed script depends on a documented function, not on `cred:::` internals, and the logic is
    tested in-process.
  - When a chapter file matching `pattern` is staged, the hook runs `crd_aud_upd()` on the working
    CSV and leaves the result **unstaged**, printing what changed and to `git add` it. Auto-staging
    would also commit unrelated unstaged review edits, and an unstaged result can be inspected with
    `git diff` and undone, which matters because `crd_aud_upd()` drops reviews it cannot place
    (with a warning). Warnings are printed, not suppressed.
  - Rscript missing, or cred not installed: print one line and exit 0 (the issue: don't block non-R
    users). An error inside the check blocks, printing the error and `git commit --no-verify`.
  - `crd_hook_install()` writes to `git rev-parse --git-path hooks` (honours `core.hooksPath` and
    linked worktrees), refuses an existing `pre-commit` unless `overwrite = TRUE`, sets the
    executable bit, and writes the path into a single-quoted `AUDIT_CSV=` line, refusing a path
    holding `'` or a newline.
  - The hook calls `Rscript` without `--vanilla`, so a report repo's `.Rprofile` (renv) puts its own
    library first.
  - The README's Roadmap section goes entirely: `readme.md` keeps roadmaps out, and the only open
    item (#2) is not built.
  - The new vignette uses `rmarkdown::html_vignette` like the existing one, and runs real git in a
    temp repo, chunks gated on `nzchar(Sys.which("git"))`.
  - "When to commit" moves from `citation-audit.Rmd` to the audit-trail vignette; `citation-audit`
    keeps one sentence and the link. "How `crd_aud_upd()` preserves your work" stays where it is,
    and the audit-trail vignette carries a short version of it rather than pointing there.
  - #17's body predates 0.14.0 (it says "exact + fuzzy join"); the vignette describes `crd_aud_upd()`
    as it is now.
  - #3's body links an issue in a private repo; nothing in this PR's text repeats it.

## Phase 1: Batch 9, docs (#34, #71, #17)

- [x] Quarto probe (#71): audit a two-chapter `.qmd` toy with `crd_aud_write(pattern = "\\.qmd$")`
      (a callout div, `#|` chunk options, a cross-ref) and record the rows in `findings.md`. Write that
      Quarto works only if the rows are right; otherwise leave Quarto out of every sentence
- [x] DESCRIPTION `Description:` rewritten by what cred checks, input limits in one sentence; `Title`
      unchanged (it is the name's expansion)
- [x] `README.Rmd`, in `readme.md`'s order: lifecycle badge (experimental) and tagline; an opening
      that says what cred checks (a cited source's support for the claim, in a document you are
      writing), names corpus search beside the audit, and says the decision it informs; Installation
      with a pin example and a NEWS link; the audit workflow; a short evaluated chunk on the toy data
      showing the `no_match` row caught (real output); a corpus-search section (`crd_store_build()`,
      `crd_store_connect()` via `cred.store_source` with no address, `crd_search()`,
      `crd_store_update()`, `crd_store_check()`, `crd_store_push()`), code only since it needs Ollama
      and ragnar; the input limits stated once (pandoc `@citekey`, sources in Zotero, chapter files
      by `pattern`); `verified` values; Learn more naming both vignettes; Citation and License.
      Roadmap removed. Re-knit `README.md`
- [x] `vignettes/citation-audit.Rmd`: "The problem" opens with the job (#71's wording), then the
      current input; "When to commit" reduced to a sentence and a link to `audit-trail`
- [x] New `vignettes/audit-trail.Rmd` (#17): the commit loop (review, Save to CSV, commit; verify new
      attachments, commit); a real temp-repo demo writing the toy audit, committing, setting a verdict,
      committing, then `git log --oneline` and `git diff HEAD~1 -- qa/citation_audit.csv`; tracing a
      verdict with `git log -G'<phrase>'` (not `-S`, which finds only the commit that added the row; findings); what `crd_aud_upd()` carries and what it names in a
      warning; why the first `crd_aud_verify_all()` run's `candidate_quotes` makes a large diff and
      why to commit it alone; when `overwrite_verified = TRUE` is right (after changing `min_score`)
      and its diff cost; Update row (in memory) versus Save to CSV (disk) in the review app; the
      pre-commit hook (written in Phase 2)
- [x] `gh repo edit --description` with the new one-liner, matching DESCRIPTION and README
- [x] NEWS bullet under a development heading; CLAUDE.md "Open Issues" drops #17 and #34/#71 if
      listed
- [x] `devtools::build_vignettes()` and `pkgdown::build_site()` locally; read both articles and the
      home page rendered

## Phase 2: Batch 10, pre-commit hook (#3)

- [x] Failing tests first, `tests/testthat/test-hook.R`, in temp git repos (`skip_if(!nzchar(Sys.which("git")))`):
      install copies the template, sets the executable bit, patches the path, refuses an existing
      hook, honours `core.hooksPath`, refuses a quote in the path; `crd_hook_check()` passes with no
      new `no_match`, blocks on a staged row new to `no_match` (including `auto` turned `no_match`),
      passes a `no_match` already in HEAD, passes one only in the unstaged working copy, treats every
      `no_match` as new when HEAD has no CSV, and passes when no CSV exists
- [x] `inst/hooks/pre-commit`: POSIX sh; repo root from `git rev-parse --show-toplevel`; skip with a
      line when Rscript or cred is missing; else `Rscript -e 'cred::crd_hook_check(...)'`, exit status
      passed through
- [x] `R/hook.R`: `crd_hook_install(repo_dir = ".", audit_csv = "qa/citation_audit.csv", overwrite = FALSE)`
      and `crd_hook_check(audit_csv, repo_dir, rmd_dir, pattern)`: staged chapter files → `crd_aud_upd()`
      on the working CSV (unstaged); read `git show :<csv>` and `git show HEAD:<csv>`; print
      `cred audit: <n> unverified | <n> new no_match`; return the blocking rows invisibly and signal the
      exit status to the hook. Runnable `@examples` on a temp git repo
- [x] A test running the shell hook end to end with a fake `Rscript` on `PATH` (missing-Rscript skip,
      exit status passed through); the real-cred path only under `R CMD check`, where the installed
      cred is the code under test
- [x] Docs: limitations in `?crd_hook_install` (`--no-verify` bypasses; no `crd_aud_verify_all()` in
      the hook; Rscript needed); the audit-trail vignette's hook section and the README line;
      `devtools::document()`; CLAUDE.md Architecture gains `R/hook.R` and `test-hook.R`, Open Issues
      drops #3

## Folded in from the plan review (review-plan.md)

- [x] Update only when the working CSV equals the index (B1); isolated git env in tests and the
      vignette, examples without commits (B2); `getNamespaceExports()` probe (B3)
- [x] Root-relative paths, absolute refused, `cat-file -e` probes; `MERGE_HEAD` counts as old;
      install writes `rmd_dir`, `pattern` and an `Rscript` fallback, LF only (G1, G2, G4, G6)
- [x] Tests: never added, staged deletion, merge, absolute path, unstaged reviews kept, `commit -a`
      end to end (AC2); README model-width and committer wording (A1); vignette hook section (G10)

## Validation

- [ ] Re-build the site after Phase 2 and read the new reference pages (O2)

- [ ] Tests pass (`devtools::test()`), `devtools::check()` clean, `lintr::lint_package()` 0 lints
- [ ] `/code-check branch` clean (three-round floor)
- [ ] PWF checkboxes match landed work
- [ ] `/planning-archive` on completion, then `/gh-pr-push` with `Bump: minor` (new exports), closing
      #34, #71, #17, #3 and #61

Verification: the hook's guard is proved by restoring the bug (compare against the working copy, or
against no HEAD filter) and watching the blocking tests go red. The docs are verified on the rendered
pkgdown pages, and every README claim is checked against the code path it describes (each quantifier
walked). The Quarto sentence exists only if the probe passed.

