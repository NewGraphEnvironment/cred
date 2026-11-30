# Code check, round 1b (branch 61-backlog-move-4-readme-audit-trail-vignet vs origin/main)

## Checklist read

- code-check.md: read the prose of every H3 under `## Mechanisms` from "A guard that fails toward pass" through "Verification that reads its own output" in full, and "A wrapper's exit is not the work" and "Zero-length, empty, and unset are three different things" in full (the `system2()` quoting rule sits in the first of those two). Not read in full: the other 8 Mechanisms H3s ("A guard's scope, escape hatches, and remedies", "A fix lands in one of two callers that share a harness", "Restore the bug and prove the guard fires", "A shared working tree, and what generators leave in it", "The probe is broken before the world is", "Written data outlives the fix", "Serialization loses meaning silently", "One fact derived twice"), nor any H3 under "Rules that stand alone", Security, or Spreadsheets and PDFs.
- code-check-r.md: read 6, "`system2(stdout = TRUE)` warns on a non-zero exit instead of raising, so a `tryCatch(error =)` around it never fires", "CSV whitespace: `trim_ws` and `strip.white` do not do what the name suggests", "Under `R CMD check`, tests run from a temp dir against the INSTALLED package", "`tempfile()` lives in the session tempdir, so a path printed in an error names a file R is about to delete", "A `pkg::` call in a test passes `devtools::test()` and fails `R CMD check` if `pkg` is undeclared", "`Rscript -e` supplies `--args` itself, so adding your own shifts every argument by one". Also grepped the whole file for `shQuote`. All other headings not read.
- code-check-shell.md: read 2, "Quoting" and "Diagnose env/PATH problems in the shell that actually runs, not the ambient one". Also grepped for `shQuote`. All other headings not read.
- code-check-spatial.md: read 0. The diff has no spatial code.

## Findings

- **[severity: bug]** R/hook.R:187 and R/hook.R:218: two of `crd_hook_check()`'s git calls pass the audit path to `system2()` without quoting it: `c("cat-file", "-e", paste0(":", rel))` and `c("cat-file", "-e", paste0(ref, ":", rel))`. The other calls in the same function do quote theirs (`shQuote(rel)` in the `diff --quiet` call, `shQuote(spec)` in `.crd_git_csv()`). `system2()` pastes its arguments into a shell command line, so an audit path containing a space is split into two arguments. The `in_index` probe then fails, and `crd_hook_check()` takes the "audit never added to git" branch and returns zero rows: the hook lets every commit through and says nothing about it. `crd_hook_install()` accepts such a path, because it refuses only a single quote or a newline. Reproduced in a scratch worktree (`pkgload::load_all()`): two identical staged CSVs, each holding one new `no_match` row, gave `crd_hook_check("qa/citation_audit.csv")` 1 row and `crd_hook_check("qa/citation audit.csv")` 0 rows. A path containing `;`, `$( )` or a backtick would also run as shell, though the person who installs the hook is the one choosing that path. Fix: `shQuote()` both arguments, as the neighbouring calls already do.
  - **Rule:** code-check.md "A wrapper's exit is not the work" ; code-check.md "A guard that fails toward pass"

The README, vignette and roxygen claims I checked against the code all hold:
- the review app's buttons "Update row", "Save to CSV" and "Reload CSV" exist;
- `crd_aud_verify_all()` skips rows already checked by machine unless `overwrite_verified = TRUE`, and never refills a person's verdict;
- `.audit_col_order` puts the columns people edit first and the long text and JSON last;
- `crd_store_connect(path, verify = FALSE)` opens a local `.duckdb` file;
- `crd_search()` returns `citation_key`, `page` and `page_end`;
- the evaluated README example renders `auto` and `no_match`;
- issues #71, #34, #17 and #3 are the issues these changes belong to.

index, diff and changed files read from file
