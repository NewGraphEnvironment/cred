# Code-check round 3 (#3, #61, #17, #34, #71)

## Checklist read

- code-check.md: prose of every H3 under `## Mechanisms` (A guard that fails toward pass; A fixture that cannot reach the failure mode; the first paragraphs of the other twelve: A proxy is not the property, Verification that reads its own output, A guard's scope, escape hatches, and remedies, A fix lands in one of two callers that share a harness, Restore the bug and prove the guard fires, A shared working tree, and what generators leave in it, A wrapper's exit is not the work, Zero-length, empty, and unset are three different things, The probe is broken before the world is, Written data outlives the fix, Serialization loses meaning silently, One fact derived twice). Rules that stand alone and Security: index lines only.
- code-check-r.md: `system2(stdout = TRUE)` warns on a non-zero exit instead of raising, so a `tryCatch(error =)` around it never fires; Under `R CMD check`, tests run from a temp dir against the INSTALLED package. Remaining headings read from the index only (about 150 not read in full).
- code-check-shell.md: Git plumbing calls whose default answers a different question; A failed `cd` lets every later command run in the directory you were already in. Remaining headings from the index only (about 85 not read in full).
- code-check-spatial.md: none apply (no spatial code); index only.

## Mechanism

The hook decides **twice**, in two places that do not talk to each other, what "the chapters" are: once from git's staged list (`.crd_git_staged()` filtered by `rmd_rel`, `pattern`, `.crd_hook_exclude`) to decide *whether* to run the update, and once from the working tree (`.aud_scan()`'s `list.files(rmd_dir, pattern)` plus `exclude`) inside `crd_aud_upd()` when it runs. Each round so far found a case where the two definitions answer differently (round 2's full-path vs basename exclude; a rename seen by one and not the other). They agree only while every staged chapter path describes a chapter that still exists in a directory that still exists. A second consequence of the same split: anything `crd_aud_upd()` raises comes back through the same exit status (1) the shell reads as "a new no_match", so a disagreement between the two definitions shows up as a blocked commit.

Places the mechanism reaches, and whether the two sides agree:

| decision | side A | side B | agree? |
|---|---|---|---|
| chapter file name match | hook: `grepl(pattern, basename(staged))` | `list.files(rmd_dir, pattern =)` (file names, same TRE regex) | agree |
| excluded chapters | hook: `.crd_hook_exclude` on basename | `crd_aud_upd()` default `exclude` on basename (round 2 fix) | agree; two literal copies of one string (hook.R line 5, audit.R lines 50 and 193), and the hook never passes `exclude`, so they agree by coincidence |
| chapter directory | hook: `dirname(staged) == rmd_rel` (non-recursive) | `list.files()` non-recursive in `file.path(root, rmd_rel)` | agree for files present |
| which chapter copy | hook triggers on the **staged** list (A, C, M, D, and with `--no-renames` both halves of a move) | `crd_aud_upd()` reads the **working tree** | **disagree** when the staged change removes the last chapter of `rmd_dir`, or `rmd_dir` itself: the trigger fires, the reader finds nothing and stops (finding 1) |
| audit path | install writes `AUDIT_CSV`; shell passes `CRED_HOOK_CSV`; R `.crd_hook_rel()` against `git rev-parse --show-toplevel` | shell `cd`s to the same toplevel | agree |
| rmd_dir spelling | install writes `.` for top level; R maps `.` to `""`; `dirname()` of a top-level path is `.`, mapped to `""` | `file.path(root, ".")` | agree |
| which index | every `git` call inherits `GIT_INDEX_FILE` (temporary index under `commit -a` / `commit <paths>`) | `:rel` read and `diff --quiet` both through it | agree (and conservative under `commit <paths>`) |
| which old copy | `HEAD`, `MERGE_HEAD` (first parent only for an octopus) | owner-decided | agree with the documented rule |
| which R and library | shell probe and check use the same `$RSCRIPT`, PATH first, recorded fallback second | documented | agree with the documented rule (a PATH `Rscript` without cred passes even when the fallback has cred; documented as "not checked") |
| test isolation | tests: `GIT_CONFIG_GLOBAL`, `HOME`, `XDG_CONFIG_HOME` (round 2 fix d) | vignette `audit-trail.Rmd`: `GIT_CONFIG_GLOBAL` only | differ only on git 2.31 (older is unsupported, newer honours `GIT_CONFIG_GLOBAL`); not raised |
| exit status | shell: any non-zero from the check is "commit stopped" | R: `quit(1)` for a new no_match, and also 1 for any error | **disagree** (finding 1) |

Round 2's fixes themselves: (a) the basename change in `.aud_scan()` is correct, and `exclude` is used nowhere else; (b) `path.expand()` is correct; (d) is correct for the tests. (c) `--no-renames` is correct for what it set out to do, and is what makes finding 1 reachable by a move.

## Findings

- **[severity: bug]** R/hook.R:195-198 (with inst/hooks/pre-commit:26-30) — When the staged change takes away every chapter of `rmd_dir` (all chapters moved into a subfolder, say `git mv 0100-*.Rmd chapters/`), or renames or removes `rmd_dir` itself (`git mv ch book`), the staged deletions count as "a chapter is staged", so `crd_aud_upd()` runs on a directory with no matching chapter (`.aud_scan()` returns NULL, then `stop("No Rmd files matched ...")`) or no directory at all (`chk::chk_dir()` error). The error makes `Rscript` exit 1, and the shell prints "cred hook: commit stopped. To commit anyway: git commit --no-verify". The commit is blocked although no row is `no_match`, against the owner's rule that only a new staged `no_match` blocks, and the message does not say that the fix is to reinstall the hook with the new `rmd_dir`. Reproduced end to end with this branch installed into a scratch library: a repo with one top-level chapter and the hook installed by default, `git mv 0100-habitat.Rmd chapters/`, then `git commit` exits 1 with `Error: No Rmd files matched in <repo>/.` followed by the "commit stopped" line. The `crd_hook_check()` call alone reproduces both shapes (the move into a subfolder, and `rmd_dir = "ch"` after `git mv ch book`). Any other error inside `crd_aud_upd()` takes the same route. One fix: run the update only when `file.path(root, rmd_rel)` exists and holds a chapter matching `pattern` and not `exclude` (or catch the update's error, report it in a message, and go on to the check), so that only the no_match check sets the exit status.
  - **Rule:** code-check.md "A guard that fails toward pass" ; code-check.md "A fix lands in one of two callers that share a harness"
  - Inside round 2's fix (c): before `--no-renames`, a move listed only its destination, which is outside `rmd_dir`, so it never triggered the update. The `git rm` of the last chapter blocked before (c) as well.

No other issues found. The prose claims checked against the code all hold: the audit's column order (`.audit_col_order`); what `crd_aud_verify_all()` fills, with and without `overwrite_verified`; `git log -G` finding the verdict commit (run: it lists both commits); the vignette's worked example (run through `knitr::purl()` with the branch loaded: it gives the outputs the prose describes); `crd_store_connect()` taking a `.duckdb` path with `verify = FALSE`; `crd_search()` returning `page` and `page_end`; `quit(status = <logical>)` in the one-line hook exiting 1 or 0.

index, diff and changed files read from file
