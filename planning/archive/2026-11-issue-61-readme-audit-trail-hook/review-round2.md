# Code-check round 2 (#3, #61)

## Checklist read

- code-check.md: all fourteen H3s under `## Mechanisms`, prose read (table rows skipped); "Documentation Staleness". Not read: 27 other headings.
- code-check-r.md: "Tests that silently do not run"; "Under `R CMD check`, tests run from a temp dir against the INSTALLED package"; "A `pkg::` call in a test passes `devtools::test()` and fails `R CMD check` if `pkg` is undeclared"; "`system2(stdout = TRUE)` warns on a non-zero exit instead of raising, so a `tryCatch(error =)` around it never fires"; "Cross-function consistency for label/string normalization". Not read: about 160.
- code-check-shell.md: "Quoting"; "Paths"; "Diagnose env/PATH problems in the shell that actually runs, not the ambient one" (opening only). Not read: about 105.
- code-check-spatial.md: none read (nothing spatial in the diff); about 115 not read.

## Findings

- **[severity: bug]** R/hook.R:310 — the hook gives `crd_aud_upd()` an absolute `rmd_dir` (`file.path(root, ...)`), and `.aud_scan()` (R/audit.R:76) applies `exclude` (`references|session-info|report-change-log`) to the full path that `list.files(full.names = TRUE)` returns, not to the file name. So in a report repository whose absolute path contains one of those words (a parent folder called `references`, a repo named `...-references`), every chapter is excluded, `crd_aud_upd()` stops with "No Rmd files matched", and the hook blocks **every commit that stages a chapter**, where the user's own `crd_aud_upd("qa/citation_audit.csv")` run from the top (`rmd_dir = "."`, so paths read `./0100-...`) works. The hook's own chapter test (`.crd_hook_exclude`, line 306) matches the basename, so the two disagree on what a chapter is. Reproduced: a repo under a `references_*` parent, audit written with `rmd_dir = "."`, committed, a chapter edit staged; `crd_hook_check()` errors `No Rmd files matched in <root>/.`. A fix is to match `exclude` against `basename(rmd_files)` in `.aud_scan()`, or run the update from `root` with a relative `rmd_dir`.
  - **Rule:** code-check-r.md "Cross-function consistency for label/string normalization"
  - Outside round 1's fix.

- **[severity: fragile]** R/hook.R:387-394 (`.crd_git_root()`) — a `repo_dir` written with `~` (`crd_hook_install("~/Projects/report")`) passes `chk::chk_dir()` (which expands the tilde) but reaches git as the literal `'~/...'`, since every argument is single-quoted and git's `-C` does no tilde expansion, so the call stops with "~/... is not inside a git repository", a false statement about a real repository. Reproduced. `crd_store_connect()` and the other path arguments in the package `path.expand()` theirs. The root was already `shQuote()`d before round 1, so this predates the fix, but it is the one input the "quote every argument" design breaks; `path.expand(dir)` before the git call fixes it.
  - **Rule:** code-check-r.md "Cross-function consistency for label/string normalization"
  - Within the scope of round 1's fix (quoting), not introduced by it.

- **[severity: fragile]** R/hook.R:402 (`.crd_git_staged()`) and the roxygen at R/hook.R:252 — the doc says the update runs when a chapter is "added, changed or deleted", but `git diff --cached --name-only` detects renames by default and lists only the destination. A chapter moved out of `rmd_dir` (`git mv 0100-habitat.Rmd archive/`) is listed as `archive/0100-habitat.Rmd`, which fails the `dirs == rmd_rel` test, so the update does not run although the chapter left the audited set. Reproduced: the CSV was left unchanged. Nothing is lost (the stale rows stay until the next update), but the documented trigger is wrong. Adding `--no-renames` lists the deletion too.
  - **Rule:** none
  - Outside round 1's fix.

- **[severity: fragile]** tests/testthat/test-hook.R:780-787 (`local_git_env()`) — isolation from the user's git config rests only on `GIT_CONFIG_GLOBAL`, which git before 2.32 ignores, and `HOME` is not redirected. On such a git with a global `core.hooksPath`, `crd_hook_install(repo, overwrite = TRUE)` in "install refuses an existing hook unless overwrite = TRUE" resolves `--git-path hooks` to the user's global hooks directory and **overwrites their real `pre-commit` hook** (the test's own `dest` assertion is on `repo/.git/hooks`, so it fails only after the write). Unlikely on a current git, but the failure is data loss on a developer's machine; also setting `HOME` (and `XDG_CONFIG_HOME`) to a temp dir closes it on every version.
  - **Rule:** code-check.md "A fixture that cannot reach the failure mode"
  - Outside round 1's fix.

## Round 1's fix, checked

- `.crd_git_args()` quotes `-C`, the root, flags, `--`, `:path` and `REF:path` specs. Under `sh` quoting each is a single literal word, and git receives exactly the same argv. On Windows `shQuote()` defaults to `type = "cmd"` (double quotes, embedded `"` escaped as `\"`), and R's `system2()` there starts the process without `cmd.exe`, so the MSVC argument parser removes the quotes and no `%` expansion happens. A user-given `repo_dir` ending in a backslash would escape the closing quote, and that fails loudly. Not flagged.
- Every `system2()` call in R/hook.R goes through `.crd_git_args()`. The examples, the vignette's `git()` helper and the test helpers `shQuote()` every path or free-text argument they pass (`repo`, `hook`, commit messages, `--format=%h %ad %s`, the `-G` phrase). The remaining unquoted arguments are fixed literals with no spaces. The vignette's unevaluated `system2("git", c("show", "HEAD:qa/citation_audit.csv"))` holds no space.
- Checked and true against the code: the docs' claim that a reworded committed `no_match` sentence carries the verdict and blocks again (reproduced with a fuzzy-matched reword); the README's `crd_store_connect()`/`crd_store_check()` statements; the vignette's review-app labels (**Update row**, **Save to CSV**, **Reload CSV**); the `overwrite_verified` scope; and the column order.

index, diff and changed files read from file
