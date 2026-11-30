# Code-check round 4 (#3, #61): branch 61-backlog-move-4-readme-audit-trail-vignet vs origin/main 43f0d7c

## Checklist read

- code-check-r.md: read in full "`tryCatch(warning = )` DISCARDS the value the expression produced", "`tryCatch()` nests its handlers, so a `stop()` in one is caught by a later one", "`system2(stdout = TRUE)` warns on a non-zero exit instead of raising, so a `tryCatch(error =)` around it never fires", "`Rscript -e` supplies `--args` itself, so adding your own shifts every argument by one", "CSV whitespace: `trim_ws` and `strip.white` do not do what the name suggests", "Under `R CMD check`, tests run from a temp dir against the INSTALLED package", "Rscript reads a script as it runs, so never edit a script while a run of it is in flight". About 150 other headings not read (index lines only; none names a tool or shape this diff uses beyond these).
- code-check-shell.md: index lines only for the hook's shell (quoting, `cd` failure, `a && b || c`, `if ! cmd; then rc=$?`); full text not opened. All other headings unread (about 110).
- code-check-spatial.md: not read (diff touches no spatial code); all headings unread.
- code-check.md: prose (tables skipped) of "A guard that fails toward pass", "A guard's scope, escape hatches, and remedies", "A wrapper's exit is not the work", "One fact derived twice"; the other ten Mechanisms H3s from their index lines only. Rules-that-stand-alone and Security headings unread (about 30).

## Round 3's fix

`R/hook.R:203-214`: `tryCatch(error =)` around `crd_aud_upd()`, failure recorded as a string and reported after `tryCatch()` returns.

- **Swallows nothing that should block.** The block decision (`hook.R:224-234`) reads only the staged CSV and HEAD/MERGE_HEAD; `crd_aud_upd()` writes only the working copy. An update that fails cannot change what is staged, so no block is lost. No handler raises inside the `tryCatch` (record-then-report, as the "nests its handlers" rule asks).
- **Warnings are not hidden.** Only `error =` is handled, so `crd_aud_upd()`'s "review could not be placed" warnings (audit.R:317, 420, 521, 535) propagate. Measured: `Rscript -e 'f(); quit(status = 0L)'` where `f()` warns prints `Warning message: ...` before exit, because each `;`-separated expression is its own top-level call. Under `options(warn = 2)` in an `.Rprofile` those warnings become errors before `write_csv()` (audit.R:549), so the update aborts before writing and is reported as "could not run": safe.
- **Half-written CSV.** Every `stop()` in `crd_aud_upd()` precedes `readr::write_csv()` (audit.R:549); after it only message assembly runs. Only an I/O failure inside `write_csv()` itself could truncate the working file, and then the message "the audit was not updated" is wrong; the working copy equalled the index (hook.R:197), so `git checkout -- <csv>` restores it. Not a finding.
- **Other paths from R to a non-zero exit that are not a block** (all exit 1, which the shell, pre-commit:27-30, reports as "commit stopped"):
  - `grepl(pattern, ...)` at hook.R:194 with an invalid regex: errors even on `character(0)` (measured: `grepl("[", character(0))` -> `invalid regular expression`, exit 1). `crd_hook_install()` never validates `pattern`, so every commit is blocked. Wrong to block: finding 1.
  - `.crd_git_staged()` stop (hook.R:308): `git diff --cached` failing means the repository is broken; blocking is acceptable.
  - `.crd_git_csv()` stop (hook.R:325): guarded by `cat-file -e` at 188/229, so unreachable in practice.
  - `readr::read_csv()` on a malformed staged or committed CSV (hook.R:326): does not error. Measured with col_character: an empty file gives 0x0 (the loop at 328-330 adds the columns), an unterminated quote gives a warning and one row, NUL/0xFF bytes give a row. No block from a parse.
  - `.crd_git_root()` / `.crd_hook_rel()` stops: unreachable from the hook (the shell has `cd`ed to the top level; install rejects absolute paths).
  - The availability probe (pre-commit:21) exits 0 on any failure, including an `.Rprofile` that errors; it never blocks.

## Enumeration (place: side A line / side B line: agree|disagree)

- **File-name match:** trigger `grepl(pattern, basename(staged))` hook.R:194 / reader `list.files(rmd_dir, pattern = pattern)` audit.R:75 (list.files matches the file name, same TRE engine): **agree**.
- **Exclude:** trigger `!grepl(.crd_hook_exclude, basename(staged))` hook.R:195 / reader `!grepl(exclude, basename(rmd_files))` audit.R:78 with `exclude = .crd_hook_exclude` passed at hook.R:205: **agree** with each other. Both disagree with a report whose audit uses a non-default `exclude`, which the hook cannot be told: finding 2.
- **Chapter directory:** trigger `dirname(staged) == rmd_rel`, non-recursive, hook.R:192-194 / reader `list.files(file.path(root, rmd_rel))`, non-recursive, hook.R:204 + audit.R:75: **agree**.
- **Staged vs working copy:** trigger reads the index (hook.R:191, `diff --cached`) / reader scans the working tree (audit.R:75, `.cit_ext_rmd(f)`): **disagree by design**. A partially staged or `git rm --cached` chapter is scanned as it is on disk. Owner-decided (update runs on the working copy and is left unstaged); the guard at hook.R:197 protects the CSV only. Not a finding.
- **Audit path and root:** `csv_path <- file.path(root, rel)` hook.R:187 / `":"rel` hook.R:188, 224 and `"REF:"rel` hook.R:229-230, `rel` stripped of leading `./` by `.crd_hook_rel()` hook.R:258 so git reads it from the top level; `root` from `rev-parse --show-toplevel` hook.R:291, the same directory the shell `cd`s to (pre-commit:19): **agree**.
- **rmd_dir spelling:** install normalises with `.crd_hook_rel()` hook.R:86 and writes `.` for the top level hook.R:111 / check normalises the env value again hook.R:185 and maps `.` to `""`, matching `dirs[dirs == "."] <- ""` hook.R:193: **agree** for `./x`, `x/`, `.`. A spelling git never prints (`a//b`, `a/./b`, a case variant on a case-insensitive disk) never matches the trigger, so the update silently never runs; no block, convenience only. Not a finding.
- **Which index (GIT_INDEX_FILE):** every git call inherits the hook's environment through `system2()` (hook.R:274, 281, 304, 323): `diff --cached` (191), `cat-file -e :rel` (188), `diff --quiet -- rel` (197) and `show :rel` (224) all read the same index, including the temporary index of `git commit -a` / `git commit <path>`. `-C root` is the hook's own working directory, so a relative `GIT_INDEX_FILE`/`GIT_DIR` resolves the same: **agree**.
- **Which old copy:** `for (ref in c("HEAD", "MERGE_HEAD"))` hook.R:227-233, both keyed by `.crd_hook_key()` hook.R:263-265 on the same readr parse (same `trim_ws`, same `na`) as `now` (224): **agree**. Initial commit: `rev-parse --verify HEAD` fails, `old` empty, every staged no_match blocks, as documented.
- **Which R and library:** probe pre-commit:21 and check pre-commit:27 use the same `$RSCRIPT` (pre-commit:10-13) from the same directory (after `cd`, line 19), so the same `.Rprofile` and library: **agree**.
- **Test isolation vs vignette:** tests `local_git_env()` test-hook.R:11-20 set GIT_CONFIG_GLOBAL, GIT_CONFIG_NOSYSTEM, HOME, XDG and unset GIT_DIR/GIT_INDEX_FILE/GIT_WORK_TREE / vignette audit-trail.Rmd:50-54 sets GIT_CONFIG_GLOBAL, GIT_CONFIG_NOSYSTEM and unsets the same three, restoring at 187-190: **agree** (the HOME/XDG difference is the accepted tradeoff; no hook is installed in the vignette).
- **Exit status:** block `quit(status = 1L)` pre-commit:27 / any uncaught R error also exits 1 (`Execution halted`), read identically at pre-commit:28-30: **disagree**. Inside `crd_aud_upd()` it is now caught (hook.R:203-207); the remaining error paths are listed under "Round 3's fix", of which only the invalid `pattern` is reachable and wrong: finding 1.

## Findings

- **[severity: fragile]** R/hook.R:74, 112 (install) and R/hook.R:194 (check) — `crd_hook_install()` checks `pattern` only with `chk_string()` and writes it into the hook. An invalid regex (`"["`, `"(0100"`) makes `grepl(pattern, basename(staged))` error on every run, even when `staged` is `character(0)` (measured: `grepl("[", character(0))` errors, exit 1). The error exits R with status 1, which the hook reads as a block (pre-commit:28-30), so every commit in the repository is stopped with "commit stopped. To commit anyway: git commit --no-verify" until the hook is reinstalled. This is the one remaining reachable path where a non-block error exits like a block. Refusing the pattern at install (`tryCatch(grepl(pattern, ""), error = ...)`) closes it.
  - **Rule:** code-check.md, "A guard that fails toward pass" (its mirror: a guard that fails toward abort on a failure unrelated to what it checks)
  - Inside a previous round's fix? no (round 3 named exit status; this path is outside its `tryCatch`)

- **[severity: fragile]** R/hook.R:5, 195, 205 — the hook always scans with cred's default `exclude`, and neither `crd_hook_install()` nor `crd_hook_check()` takes one, while `pattern` and `rmd_dir` are configurable. For a report whose audit is kept with another `exclude`, the hook's `crd_aud_upd()` rewrites the working CSV against the wrong chapter set: with a narrower exclude (a chapter whose file name contains `references`, `session-info` or `report-change-log` that the report audits), every row of that chapter, human verdicts included, is dropped ("a review whose sentence is gone is dropped"), and the hook's message tells the user to "check it with git diff, then git add it". The loss is in the unstaged working copy and recoverable from the index, but staging the hook's output as advised commits it.
  - **Rule:** code-check.md, "A guard's scope, escape hatches, and remedies" (a remedy in the message is code the caller will run)
  - Inside a previous round's fix? yes (round 3 added `exclude = .crd_hook_exclude` at hook.R:205; round 2 moved exclude to the file name)

- **[severity: fragile]** R/hook.R:136-138 (and man/crd_hook_check.Rd) — "Rewording a committed `no_match` sentence makes it a new row that carries the verdict (`crd_aud_upd()` carries it to the reworded sentence), so it blocks again until it is reviewed." `crd_aud_upd()`'s fuzzy pass (audit.R:445-517) carries a verdict only between single claims, at similarity >= 0.4, untied and uncontested. Otherwise the reworded sentence's row is `NA`, the committed `no_match` row is dropped, and nothing blocks: rewording clears the block without a review. The sentence states the opposite as universal, for exactly the case a reader would rely on it.
  - **Rule:** writing.md index, "State each claim by the code's definition"
  - Inside a previous round's fix? no

(Changed files read from the checkout at HEAD 433ea98 — R/hook.R, inst/hooks/pre-commit, R/audit.R's diff, .aud_scan() and crd_aud_upd(), the test helpers and the vignette's git chunks; the diff file's other hunks, README/NEWS/DESCRIPTION prose, sampled by grep.)

index, diff and changed files read from file
