# Code check, round 1 (late delivery)

This review was written against the round-1 diff (branch at da7893e, base origin/main 43f0d7c).
It is delivered late: by the time it was written (2026-11-30 21:26 UTC) the branch was at c3568bb,
rounds 1b to 6 had run and `planning/` was archived. Each finding below was therefore re-checked
against c3568bb in a detached worktree and is marked **fixed at c3568bb** or **live at c3568bb**.
The two live ones are prose claims, reproduced on the toy data.

## Checklist read

- code-check-r.md: read "`system2(stdout = TRUE)` warns on a non-zero exit…", "Under `R CMD check`, tests run from a temp dir…", "Tests that silently do not run", "`match()` treats NA as a matchable VALUE…", "CSV whitespace: `trim_ws`…", "`Rscript -e` supplies `--args` itself…", "`file(open = "wb", encoding = )` does not re-encode on write", "`nzchar(NA)` is TRUE…", "`tempfile()` lives in the session tempdir…", "A `pkg::` call in a test passes `devtools::test()`…", "`normalizePath()` renames through a symlink…", "Read-back shape must match write-back shape", "`expect_message(expr, regexp)` checks only the FIRST condition…" (13 read; the other 120 or so not read in full).
- code-check-shell.md: read "Quoting", "Paths", "Diagnose env/PATH problems in the shell that actually runs…", "Git plumbing calls whose default answers a different question", "A failed `cd` lets every later command run…", "`if ! cmd; then rc=$?` captures the negation…", "`pwd` keeps typed case; key on `env pwd -P`", "A verification command can be shadowed by a shell function or alias" (8 read; about 67 not read in full).
- code-check-spatial.md: none read (the diff touches no spatial code; all ~100 not read).
- code-check.md: read the prose of all 14 H3s under `## Mechanisms` (tables and evidence blocks skipped); no "Rules that stand alone" sections read in full.

## Findings

### Live at c3568bb

- **[severity: fragile]** README.Rmd:134 — "a review it cannot place is named in a warning, for you to redo" is false for the common case of a sentence rewritten past the similarity threshold. Reproduced at c3568bb: a chapter with two `@smith2020SalmonHabitat` rows set to `yes` (notes "ok") and `no`; the first sentence rewritten to a different claim with the same key; `crd_aud_upd()` raised **0 warnings** and the new row came back `verified = NA, notes = NA`, so the `yes` and its note were dropped silently. That matches CLAUDE.md ("a review no row took is named in a warning when an edited sentence resembled it … one whose text is gone is dropped") and the audit-trail vignette ("a review whose sentence is gone is dropped"), not the README. A reader relying on the README sentence expects a warning before a review disappears; the hook makes this more likely to bite, since it runs the update unattended at commit. The sentence needs the same carve-out the vignette has.
  - **Rule:** code-check.md "A guard's scope, escape hatches, and remedies"

- **[severity: fragile]** vignettes/audit-trail.Rmd:115 and :138 — "each row is one long line" and "Every change to a row rewrites its whole line, so a phrase from the claim finds each commit that changed anything about it" are false on the vignette's own data. Running the vignette's chunks at c3568bb gives 3 rows over 8 physical lines: the `quote` column of the auto row holds an embedded newline, so the record spans several lines, and `page_or_section`, `candidate_quotes` and `row_id` sit on its last line, away from `paraphrase`. Adding two commits that changed only that row's `page_or_section` (and in one, `candidate_quotes`), then running `git log -G "in the study area"` (a phrase of the claim, absent from its quote and candidates) listed only the first two commits, not the two that changed the row. The vignette's own example still works only because `verified` and `notes` precede `paraphrase` on the record's first line. A reader tracing a re-verification (`overwrite_verified = TRUE` changing quotes and pages) with this recipe misses those commits, and the "one long line" premise also misdescribes what `git diff` shows.
  - **Rule:** code-check.md "A guard's scope, escape hatches, and remedies"

### Fixed at c3568bb (real in the round-1 diff)

- **[severity: bug]** R/hook.R:187 and :218 (round-1 diff) — `.crd_git_ok(root, c("cat-file", "-e", paste0(":", rel)))` and the `HEAD:`/`MERGE_HEAD:` form passed `rel` to `system2()` unquoted, while `.crd_git_csv()` and the `diff --quiet` call quoted theirs. `crd_hook_install()` accepts an audit path with a space (it refuses only `'` and newlines), and with one the shell splits the argument: measured, `git cat-file -e :qa/citation audit.csv` through `system2()` exits 129 ("too many arguments"), so `in_index` was FALSE and `crd_hook_check()` returned zero rows for every commit, passing a new `no_match` silently. Shell metacharacters in the path would also have run. Fixed by 2646988 (`.crd_git_args()` quotes every argument); re-run at c3568bb, the same repository blocks 1 row.
  - **Rule:** code-check.md "A wrapper's exit is not the work" ; code-check.md "A guard that fails toward pass"

- **[severity: fragile]** R/hook.R:286 (round-1 diff) — `git diff --cached --name-only -z --diff-filter=ACMRD` without `--no-renames` lists only a rename's new path, so a chapter renamed to a name outside `pattern` or `rmd_dir` (which removes it from the audit) did not count as a staged chapter and the update did not run, against the roxygen's "added, changed or deleted". Fixed by 0aa8eaa (`--no-renames`).
  - **Rule:** code-check-shell.md "Git plumbing calls whose default answers a different question"

- **[severity: fragile]** R/hook.R:198 with inst/hooks/pre-commit:27 (round-1 diff) — an error in the `crd_aud_upd()` step left Rscript at status 1, which the hook reported as "commit stopped", although the documented contract is that only new `no_match` rows block. Fixed by 433ea98 (a failed update is reported instead of blocking).
  - **Rule:** code-check.md "A guard that fails toward pass"

### Checked and not a finding

- crd_hook_check()'s roxygen claim that rewording a committed `no_match` sentence carries the verdict: reproduced at c3568bb, `crd_aud_upd()` gave the reworded row `verified = no_match`, so it does block again as stated.

index, diff and changed files read from file
