# Code-check round 2: #45 WAL-safe Zotero read

## Checklist read

- code-check.md: the prose of all 14 H3s under `## Mechanisms` (table rows skipped); 0 of the 24 other H3s read (none matched this diff's tools or shapes).
- code-check-r.md: 10 headings read: "Copy a live SQLite database with its `-wal`"; "`dbConnect(SQLite(), path)` CREATES the file, so a read has a write side effect"; "`tempfile()` lives in the session tempdir, so a path printed in an error names a file R is about to delete"; "`chk::chk_whole_number()` passes `Inf` and near-whole doubles"; "`tryCatch()` nests its handlers, so a `stop()` in one is caught by a later one"; "A `function(...)` mock hides arguments the real callee no longer accepts"; "Under `R CMD check`, tests run from a temp dir against the INSTALLED package"; "A `pkg::` call in a test passes `devtools::test()` and fails `R CMD check` if `pkg` is undeclared"; "Base `file.info()` has no inode column, so `file.info(x)$ino` is NULL and any comparison of it passes"; "`on.exit()` at a script's top level never fires". 124 of 134 not read.
- code-check-shell.md: 0 of 75 read (no shell in the diff).
- code-check-spatial.md: 0 of 99 read (no spatial code in the diff).
- Index, diff and changed files read from file.

## Round-1 fix (ownership registry): reviewed, holds

`.crd_zot_connect()` records the exact path `crd_zot_snapshot()` returned, and `.crd_zot_disconnect()` recovers it from `con@dbname`. RSQLite 3.53.3 keeps a URI `dbname` verbatim (`is_url_or_special_filename()` skips `normalizePath()`), so the key round-trips. A connection opened on a caller's own snapshot, or on the immutable fallback in `.crd_zot_key_from_path()`, is not in the registry and is not removed. The test "a snapshot the caller took is theirs" opens the caller's snapshot directly (it has no `-wal`), so it would fail under the round-1 name-and-place rule, which means it reaches the defect. `test-zotero.R` run in a detached worktree: 46 expectations, 0 failed, 0 errors, 0 skipped.

## Findings

- **[severity: fragile]** R/zotero.R:103-120 (`crd_zot_snapshot()` retry loop), and R/zotero.R:584-589 (`.crd_zot_key_from_path()` fallback). A failed copy is reported as Zotero writing. `.crd_zot_copy_files()` returns `all(file.copy(...))`, and `file.copy()` returns FALSE with only a warning on ENOSPC, EACCES or any other I/O error. The loop treats `ok = FALSE` exactly like a changed size or mtime: it retries `tries` times with sleeps, then aborts with class `cred_zot_snapshot_unstable` and the message "zotero.sqlite changed while it was copied ... Zotero is writing to it, perhaps syncing. Retry once it settles, or quit Zotero." Reproduced: with a `-wal` the process cannot read, the call took about 1 s and raised that class and that message, with "Permission denied" only in the trailing `file.copy` warnings. A full temp volume behaves the same way, and that is a realistic case, since every read now copies the whole database. Retrying and quitting Zotero cannot fix either. In `crd_search()` it is worse: the `cred_zot_snapshot_unstable` handler in `.crd_zot_key_from_path()` catches the copy failure and silently reads the stale checkpoint, warning that "Zotero was writing to its database throughout the copy". That is the wrong cause, and keys added since the checkpoint come back NA. Fix: separate the two outcomes. Raise a different error (or the copy's own warning) when `file.copy()` fails, and keep `cred_zot_snapshot_unstable` for a state change alone.
  - **Rule:** code-check.md "A guard's scope, escape hatches, and remedies"
