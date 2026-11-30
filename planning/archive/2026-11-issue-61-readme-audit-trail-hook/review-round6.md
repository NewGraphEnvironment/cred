# Code-check round 6 — c40eeb2 (CLAUDE.md, R/hook.R architecture entry)

## Checklist read

code-check.md "Documentation Staleness" (line 1569). Diff read from file
(`/var/folders/mg/h910y2c54fsc99qj74dyrjph0000gn/T//codecheck.W2toqd/diff6`).

## Claims checked against the checkout

| Claim in the new text | Code | Verdict |
|---|---|---|
| crd_hook_install() writes the CSV path, chapter dir, pattern and exclude into the hook | R/hook.R:125-128 `set()` fills AUDIT_CSV, RMD_DIR, PATTERN, EXCLUDE (plus RSCRIPT_FALLBACK); template inst/hooks/pre-commit:5-8 carries each line, and :27-28 passes all four to crd_hook_check() | holds |
| regexes validated | R/hook.R:94-101 runs `grepl()` on `pattern` and `exclude`, stops on error | holds |
| crd_hook_check() blocks staged rows new to no_match against HEAD and MERGE_HEAD | R/hook.R:243-253: staged copy (`:rel`), `no_match` keys from HEAD and MERGE_HEAD unioned, block = staged `no_match` not in that set | holds |
| runs crd_aud_upd() on the working CSV, unstaged | R/hook.R:223 calls it on `csv_path` (working file); nothing runs `git add` | holds |
| only when it matches the index | R/hook.R:216 `git diff --quiet -- rel` (working vs index) gates the call; :215 also requires a staged chapter, `in_index` and the file existing (narrower conditions the entry does not mention, consistent with "only when") | holds |
| reports a failed update rather than blocking | R/hook.R:222-229: `tryCatch()` records the message, prints it after return, and execution continues to the check | holds |

Note, not a finding: the unchanged context line says crd_hook_install() "writes
inst/hooks/pre-commit"; it reads that template and writes a filled copy into the
repository's hooks directory (R/hook.R:104-108, 115-134). The line predates this
commit and reads as shorthand for "the inst/hooks/pre-commit hook".

## Clean

No issues found.
