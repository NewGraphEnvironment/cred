# Plan review for #61 (background Plan agent, spawned 2026-11-30T17:40Z)

Blockers raised: 3
Owner forks: 0

Reviewed the baseline task_plan.md against #61, #34, #71, #17, #3 and the code, while Phase 1
was in progress. Each finding with its verdict; probes noted where one was run.

## Blockers

- **B1 — the hook's `crd_aud_upd()` can destroy unstaged review edits.** A review saved from the
  app and not yet staged lives only in the working CSV; `upd` drops reviews it cannot place and
  rewrites the file, and no git object holds the earlier copy. **Accepted:** `upd` runs only when
  the working CSV equals the index (`git diff --quiet -- <csv>`); otherwise one line says it was
  not updated. Test: unstaged reviews survive a chapter commit.
- **B2 — real git in the vignette, tests and examples needs an isolated environment.** CI runners
  have no identity; a developer's global `commit.gpgsign`, `color.ui` or `core.hooksPath` would
  hang a build, colour output, or send the install test into the real global hooks directory.
  **Accepted:** tests and the vignette set `GIT_CONFIG_GLOBAL` to `nullfile()`,
  `GIT_CONFIG_NOSYSTEM=1`, author and committer env vars, and unset `GIT_DIR`, `GIT_INDEX_FILE`,
  `GIT_WORK_TREE` (the vignette restores them in its cleanup chunk). Examples make no commits.
- **B3 — the exit-status contract.** **Already as reviewed in the draft:** `crd_hook_check()` only
  returns; the shell probes for cred exporting `crd_hook_check` (exit 0 with a line if not), and
  an error in the check exits non-zero with the `--no-verify` hint. Probe switched to
  `getNamespaceExports()`.

## Gaps

- **G1 `git show` edge cases.** Accepted: probe with `git rev-parse -q --verify HEAD` and
  `git cat-file -e`; `audit_csv` is root-relative with `/`; absolute paths refused; every command
  runs `git -C <toplevel>`. Tests: unborn HEAD, CSV staged for deletion, CSV never added. Both
  copies read all-character.
- **G2 merges and amend.** Accepted: a row `no_match` in `MERGE_HEAD` also counts as old.
  `--amend` documented as a limitation.
- **G3 injection into R code.** Already avoided: the path reaches R through an environment
  variable.
- **G4 install takes no `rmd_dir`/`pattern`.** Accepted: `crd_hook_install()` writes both into the
  hook as it writes the CSV path (refusing `'` and newline); staged detection uses
  `git diff --cached --name-only -z --diff-filter=ACMRD`, basename against `pattern`, then
  `exclude`'s default.
- **G5 hooks path resolution.** Probed: `--path-format=absolute` resolves a relative
  `core.hooksPath` against the working directory, and from a linked worktree returns the main
  checkout's hooks. Accepted: git runs from the toplevel, and the install message says hooks are
  shared by every worktree of the repository. No global-hooksPath warning (declined: the message
  names the path written).
- **G6 Windows and GUI clients.** Accepted: the hook is written with LF through a binary
  connection; install records `file.path(R.home("bin"), "Rscript")` as a fallback when `Rscript`
  is not on `PATH`; shell tests `skip_on_os("windows")`.
- **G7 summary and blocked text.** Accepted: the counts are of the staged copy, said in the line;
  the blocked text says how to unblock; a reworded committed `no_match` sentence blocking again is
  documented and tested.
- **G8 fast path before starting R.** Declined: `pattern` is an R regex, and re-implementing chapter
  detection in sh would diverge from the check's.
- **G9 `-S` versus `-G`.** Already fixed in Phase 1 (findings, "Tracing a verdict").
- **G10 vignette hook section.** Accepted: covers `overwrite_verified = TRUE` turning `auto` into
  `no_match` (the hook then blocks), and Reload in an open review app after the hook's update.
- **G11 child Rscript under R CMD check.** Accepted: the end-to-end test sets `R_TESTS = ""`. It
  stays gated on the installed copy exporting `crd_hook_check` (true under check).
- **G12 CLAUDE.md.** Accepted: line 3's "bookdown reports" and the Architecture entries. The
  `?crd_store_connect` sentence saying pushing is out of scope is noted for its own issue, not
  fixed here.
- **G13 README.html tracked.** Probed: `devtools::build_readme()` left it unmodified (git status
  clean for it). Declined, out of scope.
- **G14 existing hooks.** Accepted: `?crd_hook_install` gives the one line to call from an existing
  hook.

## Assumptions

- **A1 two README claims wrong.** Accepted: the model check is of vector width; git records the
  committer, not the reviewer. Both reworded.
- **A2 Rscript without `--vanilla`.** Accepted with a documented note: a project's `.Rprofile`
  (renv) runs on each commit.
- **A3 Quarto.** Fine as done.

## Ordering

- **O1 About text changed before review.** Already done in Phase 1; it describes capabilities
  `main` already has, so left.
- **O2 rebuild after Phase 2.** Accepted: Validation rebuilds the site.
- **O3 one PR.** As planned.

## Scope

- **S1 Title unchanged.** Accepted: said in the PR body.

## Acceptance

- **AC1 claim-to-code record.** Accepted: a table in findings.md.
- **AC2 test matrix.** Accepted as listed under G1, G2, B1, plus `git commit -a` end to end.
- **AC3 examples.** Accepted: they make no commits.

## Files the plan names

README.Rmd
README.md
DESCRIPTION
vignettes/citation-audit.Rmd
vignettes/audit-trail.Rmd
inst/hooks/pre-commit
R/hook.R
tests/testthat/test-hook.R
NEWS.md
CLAUDE.md
