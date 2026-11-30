## Outcome

Backlog move 4 (#61): batches 9 and 10 in one PR. The README, DESCRIPTION, the GitHub About
text and the citation-audit vignette now describe cred by what it checks, a cited source's
support for a claim in a document you are writing, rather than by bookdown and `@citekey`
(#71). The README covers the evidence store beside the audit and has a worked example on the
toy data with real output, and its roadmap of shipped work is gone (#34). The new
`vignette("audit-trail")` (#17) runs real git in a temp repo to show the commit loop, reading
what changed between commits, and tracing a verdict with `git log -G`. The new
`crd_hook_install()` and `crd_hook_check()` (#3) add a pre-commit hook. Following the owner's
gate decisions, the default audit path is `qa/citation_audit.csv`, and only staged rows new to
`no_match` against HEAD (or MERGE_HEAD) block a commit. A probe found that Quarto chapters do not
audit correctly yet: cross-references are read as citation keys, and chapter order assumes
`.Rmd`. So Quarto is left out of the docs and filed as #73. The code check found and fixed one
pre-existing bug outside the hook: `.aud_scan()` matched `exclude` against the whole path.

Learned:
- `git log -S` finds only the commits that add or remove a row; `-G` with the citation key, which
  sits on a row's first line beside its verdict, finds every commit that changed the verdict.
- Under `R CMD check`, a bare `Rscript` on `PATH` is a stub that refuses to run, and callr sets
  library paths in a profile that child processes do not read.
- A hook's best-effort step must not share an exit status with its guard (round 3).

## Measurement

`/code-check branch` ran nine rounds and ended on an enumeration: the 11 places where the hook and
`crd_aud_upd()` each decide something, all agreeing after round 4 (`review-verdict.md`).
Findings fixed per round:

| Round | Fixed | What |
|---|---|---|
| 1 | 1 | unquoted git arguments in `system2()` |
| 2 | 4 | `exclude` matched on the full path, `~` repo_dir, renames, test HOME |
| 3 | 1 | inside round 2's fix: a moved chapter blocked the commit |
| 4 | 3 | regex validation, configurable `exclude`, a roxygen overclaim |
| 5 | 1 | a CLAUDE.md line |
| 6 | 0 | clean |
| 1 (late) | 2 | two prose claims, after the PR opened: unplaced reviews and `git log -G` by claim phrase |
| 7 | 1 | the reworded README and vignette sentence still short of `crd_aud_upd()`'s rule: cut to a pointer to `?crd_aud_upd` |
| 8 | 1 | one clause of the cut sentence (a deleted sentence leaves no row): cut |
| 9 | 0 | clean |

Round 1's first reviewer missed its 60-minute deadline; its replacement delivered, and the
original delivered after the PR opened, with two prose findings still live. Each code fix was
proved by mutation.

The final suite had 0 failures in 2455 passes. The hook's end-to-end path passed against the
branch installed to a scratch library: 33 tests, 61 expectations, none skipped. `R CMD check`
gave 0 errors, 0 warnings and 4 notes, none from this branch.

## Evidence

Review rounds: `review-round*.md`, `review-plan.md` and `review-verdict.md` in this directory.
Quarto probe and the README claim-to-code table: `findings.md`.

Closed by: the pull request for branch 61-backlog-move-4-readme-audit-trail-vignet
