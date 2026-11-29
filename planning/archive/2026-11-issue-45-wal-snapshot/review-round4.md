# Code-check round 4: #45 (WAL-safe Zotero read)

## Checklist read

- code-check.md: every H3 under `## Mechanisms`, prose in full (table rows skipped); from Rules that stand alone, "Percent-encode a URL at construction, not at consumption".
- code-check-r.md, by heading: "Copy a live SQLite database with its `-wal`"; "`dbConnect(SQLite(), path)` CREATES the file, so a read has a write side effect"; "`tempfile()` lives in the session tempdir, so a path printed in an error names a file R is about to delete"; "`tryCatch()` nests its handlers, so a `stop()` in one is caught by a later one"; "`tryCatch(warning = )` DISCARDS the value the expression produced"; "Do not abort inside a handler for a warning raised from C++; note it and abort after the call returns"; "Base `file.info()` has no inode column, so `file.info(x)$ino` is NULL and any comparison of it passes"; "A `function(...)` mock hides arguments the real callee no longer accepts"; "`chk::chk_whole_number()` passes `Inf` and near-whole doubles"; "Under `R CMD check`, tests run from a temp dir against the INSTALLED package"; "testthat 3e `expect_message()` returns the condition, not the expression's value". 11 read; the rest not read (no tool, shape or pattern in the diff).
- code-check-spatial.md, by heading: "A GeoPackage is a SQLite database, and that leaks in three ways"; "Restoring a GeoPackage from a copy: refuse sidecars before the first read, delete them before the copy-back". 2 read; the rest not read.
- code-check-shell.md: 0 headings read (the diff has no shell).
- Index, diff and changed files read from file.

## Probes run (detached worktree of HEAD, removed afterwards)

- `tests/testthat/test-zotero.R` under `NOT_CRAN=true`: 49 expectations, 0 failed, 0 errors, 0 skipped.
- Snapshot taken while a writer held an open write transaction whose cache had spilled about 1.5 MB of uncommitted frames into the `-wal`: the copy held the one committed row only. So a stable copy taken during an idle-but-open transaction is still a committed state.

## The three earlier fixes under the round-3 mechanism

1. **Ownership by registry** (`.crd_zot_owned`). Keys are paths `tempfile()` just created, so they cannot equal a caller's path. A caller's own snapshot is folded and has no `-wal`, so reading it goes through the immutable branch and is never registered. A stale entry (dbConnect failing after `assign`) leaves its directory in place, so `tempfile()` cannot hand that name out again. Holds.
2. **Copy error vs Zotero writing** (`!ok && !changed`). `before` is read ahead of `file.exists(pair)`, so a log that appears or goes between the two shows up as `changed`. A file that vanishes mid-copy changes state too. Nothing produces "copy failed, both files held still" except a fault in the copy itself. Holds.
3. **Writable copy** (`copy.mode = FALSE`). R's copy goes through `fopen("wb")`, so the new file takes `0666 & ~umask` and none of the source's mode, ACLs or flags. Only a umask that strips owner write breaks it, and the fold then stops classed (`cred_zot_snapshot_fold`), not silently. Holds.

## Every remaining inference from a proxy, with a verdict

| Where | Inferred | From | Verdict |
|---|---|---|---|
| `.crd_zot_has_wal` | log holds uncheckpointed commits | `-wal` size > 0 | Superset: a zero-length or absent log holds no frames. A non-empty log that was already checkpointed costs an unneeded copy, which is the safe direction. OK |
| `state()` | file unchanged | size + mtime | Accepted (coarse timestamps) |
| `ok` | copy complete | `all(file.copy())` | R's copy leaves `fclose()` and `ferror()` on the reader unchecked, so a truncated copy could in principle report TRUE. A short read from a live file changes `state()`, which catches it. A full disk on the last buffered block would also fail the fold (it needs a `-shm` and writes pages), which stops classed. Not a finding |
| `ok && !changed` | consistent pair | the above | Holds. Probe above: uncommitted spilled frames are dropped on recovery |
| `changed` → retry / unstable | Zotero writing | either file moved | A copy failure and a write in the same try are reported as unstable, so crd_search falls back with a warning. Accepted design |
| fold check | log folded in | `journal_mode == "delete"` and no `-wal` left | SQLite deletes the log on leaving WAL only after a complete checkpoint, so these two together imply the fold. OK |
| `.crd_zot_disconnect` | snapshot is cred's | registry membership, keyed by `con@dbname` stripped of `file:` and `?…` | The key round-trips verbatim (the leaves-no-copy test passes). A path holding `?` misses the key and leaves the copy behind (accepted, safe direction) |
| fallback in `.crd_zot_key_from_path` | Zotero writing | class `cred_zot_snapshot_unstable` | Accepted; copy and fold errors still stop |
| `from` length 0 → `ok` TRUE | — | main file deleted after `.crd_zot_db_path` | Unrealistic. Even so it is not silent: a later query hits "no such table", or the fold sees "a log was left beside the copy". OK |
| URI for snapshot path | path opens as given | `paste0("file:", path, "?…")` with no percent-encoding | A session tempdir containing `%` or `#` would fail to open with an error, not misread. The live-path URI was built the same way before this diff. OK |

The roxygen and NEWS sentences saying every cred read takes a snapshot when a log is present are true except under crd_search's accepted fallback, and that fallback warns. This is not a failure and is not reported.

## Clean
No issues found.
