# Code-check round 5 (#3, #61)

## Checklist read

- code-check-r.md: read in full `tryCatch(warning = )` DISCARDS the value the expression produced; `tryCatch()` nests its handlers, so a `stop()` in one is caught by a later one; `system2(stdout = TRUE)` warns on a non-zero exit instead of raising; Under `R CMD check`, tests run from a temp dir against the INSTALLED package; `Rscript -e` supplies `--args` itself; `file(open = "wb", encoding = )` does not re-encode on write; CSV whitespace: `trim_ws` and `strip.white`; `tempfile()` lives in the session tempdir; `match()` treats NA as a matchable VALUE. 9 read, 125 not read.
- code-check-shell.md: read in full Git plumbing calls whose default answers a different question; Quoting; Diagnose env/PATH problems in the shell that actually runs; `if ! cmd; then rc=$?` captures the negation; A failed `cd` lets every later command run in the directory you were already in; git pathspec excludes: use the long form. 6 read, 69 not read.
- code-check-spatial.md: no heading names a tool, shape or pattern this diff uses. 0 read, 99 not read.
- code-check.md: the prose of every H3 under `## Mechanisms` (table rows skipped) through "A guard's scope, escape hatches, and remedies"; the later mechanisms read by index line only. 0 of the standalone rules read in full.

## Round 4's fixes

**(a) Regex validation (R/hook.R:94-101).** `grepl(x, "")` with default flags (TRE, extended, not perl, not fixed) is the same engine and flags as the check's `grepl(pattern|exclude, basename(staged))` (hook.R:213-214) and `.aud_scan()`'s `list.files(pattern =)` / `grepl(exclude, basename())` (audit.R:75, 78). TRE compiles before matching, so the empty input is enough. Probed on R in a UTF-8 locale: `[`, `(`, `a{`, `x**`, `\`, `a{2,1}` fail in all three of `grepl(p, "")`, `list.files(pattern = p)` and `grepl(p, "<name>")`; `*`, `+a`, `?` pass in all three. Agree.

**(b) EXCLUDE plumbing.** R (`set()`, hook.R:119-128) writes `EXCLUDE='<value>'`, having refused `'`, CR and LF (hook.R:84-91); inside sh single quotes `$`, backtick, backslash, `"`, `|`, `;`, `&`, `*`, `?`, `~` are literal; `CRED_HOOK_EXCLUDE=$EXCLUDE` is a prefix assignment (no field splitting or globbing, no tilde expansion of an expansion's result); `Sys.getenv()` returns it. Probed end to end in a scratch worktree: `crd_hook_install(exclude = "a$HOME`echo pwned`\\d\"|;& *?~x\\\\", pattern = "^[0-9]{4}-.*\\.Rmd$|\\$\\(")`, then the hook's settings lines and its env-passing line run under `sh`: both values came back `identical()` to what was passed, nothing executed. Agree.

**(c) Reworded roxygen (hook.R:152-155).** Checked against crd_aud_upd(): the fuzzy pass's `free` uses `has_manual` (audit.R:350), which counts any non-NA `verified`, so a machine `no_match` on a single-claim row is carried to the reworded sentence (audit.R:463, 516-524), giving a new key that is `no_match` and not in HEAD's no_match keys, so it blocks once staged; where the pass declines (below `min_similarity`, a tie, contested, a multi-claim row, or the split step clearing machine verdicts at audit.R:279) the new row is NA and does not block. The sentence is accurate.

## Enumeration (place: hook side / crd_aud_upd side: verdict)

- File-name match: hook.R:213 `grepl(pattern, basename(staged))` / audit.R:75 `list.files(pattern =)` matches file names: agree (list.files skips dot-files; only a custom pattern could stage-trigger on one, and the update then changes nothing, so no block).
- Exclude: hook.R:214 `!grepl(exclude, basename(staged))` / audit.R:78 `!grepl(exclude, basename(rmd_files))`, the same value through hook.R:224: agree. (`exclude = ""` excludes everything on both sides: the hook never updates and crd_aud_upd() stops; consistent.)
- Chapter directory: hook.R:211-213 `dirname(staged) == rmd_rel` / audit.R:75 non-recursive `list.files(rmd_dir)` with rmd_dir = `file.path(root, rmd_rel)` (hook.R:223): agree.
- Staged vs working copy: trigger reads the index (hook.R:210), update reads the working tree (hook.R:223), check reads `:rel` (hook.R:243): agree, by design. The guard `git diff --quiet -- rel` (hook.R:216) would pass on an edited CSV flagged `--skip-worktree`/`--assume-unchanged` (Git plumbing rule); no realistic audit carries that flag, not raised.
- Audit path and root: hook.R:206 `file.path(root, rel)`, :207/:243 `:rel`, :216 pathspec `rel` from `-C root` / crd_aud_upd(csv_path): agree. (A `rel` with glob characters is also read as a glob pathspec at :216, so another file's unstaged change could skip the update; never a block. Not raised.)
- rmd_dir spelling: hook.R:204/:213 / audit.R:75: accepted tradeoff, unchanged.
- Which index: every git call inherits `GIT_INDEX_FILE` (relative to the top level, which is both the hook's cwd and `-C root`): agree.
- Which old copy: hook.R:246-252 HEAD and MERGE_HEAD: agree with the owner's decision.
- Which R and library: inst/hooks/pre-commit:11-15 picks one `$RSCRIPT`, used for both the probe (:22) and the check (:27-28); the update is the same namespace's crd_aud_upd(): agree.
- Test isolation vs vignette: accepted tradeoff, unchanged.
- Exit status: pre-commit:28-31 passes R's status through; the update's error is caught and reported (hook.R:222-229), only `nrow(b) > 0L` or an uncaught error elsewhere sets 1: agree. An invalid-UTF-8 staged file name was probed: `grepl()` warns and returns FALSE (not NA), so `any(chapter)` cannot be NA and cannot error.

## Findings

- **[severity: fragile]** CLAUDE.md:53-54 — the architecture line still says crd_hook_install() writes "the CSV path, chapter dir and pattern"; round 4 added `exclude` (hook.R:128, pre-commit:8), so the contributor text understates what the hook carries and is the copy a later session would read before touching the exclude plumbing. Prose only; nothing fails.
  - **Rule:** code-check.md, Documentation Staleness
  - Inside a previous round's fix? yes (round 4 (b))

No bug or security finding. Round 4's three fixes hold, and the enumeration re-walk finds no disagreement.

index, diff and changed files read from file
