# Code-check round 3, #45 (WAL-safe Zotero read)

## Checklist read

- code-check.md: the prose of all fourteen H3s under `## Mechanisms` (table rows skipped), plus
  "Percent-encode a URL at construction, not at consumption"; the other stand-alone, Security and
  Spreadsheet headings not read (they name no tool or shape this diff uses).
- code-check-r.md: "Copy a live SQLite database with its `-wal`", "`dbConnect(SQLite(), path)`
  CREATES the file, so a read has a write side effect", "`tempfile()` lives in the session
  tempdir, so a path printed in an error names a file R is about to delete",
  "`chk::chk_whole_number()` passes `Inf` and near-whole doubles", "`tryCatch()` nests its
  handlers, so a `stop()` in one is caught by a later one", "A `function(...)` mock hides
  arguments the real callee no longer accepts"; the rest not read.
- code-check-spatial.md: "Restoring a GeoPackage from a copy: refuse sidecars before the first
  read, delete them before the copy-back"; the rest not read.
- code-check-shell.md: no heading read (the diff has no shell).
- Index, diff and changed files read from file.

Runs: `test-zotero.R` on a detached worktree of HEAD, `NOT_CRAN=true`: 47 expectations, 0 failed,
0 errors, 0 skipped. Probes below were run on copies in the scratchpad; the worktree is removed.

## Findings

- **[severity: fragile]** R/zotero.R:39 (`.crd_zot_copy_files`), reached from R/zotero.R:145-147
  (the fold) — `file.copy()` keeps its default `copy.mode = TRUE`, so the snapshot inherits the
  source's mode bits. When `zotero.sqlite` (or its `-wal`) is not writable by its owner (mode
  0444), the copy is not writable either, and the fold's `PRAGMA wal_checkpoint(TRUNCATE)` stops
  with `attempt to write a readonly database`. Measured: a WAL-mode fixture with one pending
  commit, both files chmod 0444: `crd_zot_snapshot()` and `crd_zot_src_lookup()` both error; the
  immutable read this diff replaces would have read it (stale, but read). Because `.crd_zot_connect()`
  snapshots whenever a non-empty `-wal` exists, this reaches every lookup, every store build and
  `crd_search()`'s key resolution (unclassed error, so no fallback). The copy is cred's own file in
  cred's own directory, so its writability should not come from the source:
  `file.copy(..., copy.mode = FALSE)` gives an owner-writable copy (verified: `file.access(, 2)`
  0 with it, -1 without). Same path, secondary: the error is raised by `dbGetQuery()` before
  `RSQLite::dbDisconnect(con)` at R/zotero.R:148, so the connection to the copy leaks while
  `on.exit` deletes its directory, and the intended "Could not fold the write-ahead log" message is
  never reached (any fold failure surfaces as RSQLite's raw text instead).
  - **Rule:** none

## The mechanism behind rounds 1 and 2, and where else it reaches

Shared assumption: **a cause or an owner is read off an outcome that more than one state
produces.** Round 1 read "cred made this snapshot" off a directory's name and place, which a
caller's own `crd_zot_snapshot()` shares; round 2 read "Zotero is writing" off "the attempt was
rejected", which a failed copy also produces. Both are code-check.md "A proxy is not the property".
This round's finding is the same assumption from the other side: "the copy is cred's, so cred can
write it", where writability is in fact a property carried over from the source file.

Every inference of that shape in the diff, with its verdict:

| Inference | Other state producing the same observable | Verdict |
|---|---|---|
| `.crd_zot_owned` membership => connect made it, may delete (R/zotero.R:186) | none: only `.crd_zot_connect()` assigns; key is the exact path it built | holds |
| `con@dbname` text => the file opened (R/zotero.R:182) | a path holding `?` parses short | misses the registry, so nothing is deleted (fails safe); holds |
| `!ok && !changed` => copy fault (R/zotero.R:101) | none measured; `file.copy()` returns FALSE on a full volume (probed on a 3 MB disk image: FALSE, partial file, which the abort's `on.exit` removes) | holds |
| `changed` (size+mtime) => content changed (R/zotero.R:87-90) | a same-size WAL restart inside one mtime tick | holds on nanosecond-mtime filesystems (APFS, ext4, NTFS), as the checklist's measured rule prescribes; reachable only where mtime is coarse (HFS+, FAT, some network shares). Not a finding |
| unstable after `!ok && changed` on every try => "Zotero was writing" (R/zotero.R:113-121, used by the fallback at R/zotero.R:604) | a copy fault while Zotero also writes each try | the warning is true (Zotero was writing) and the outcome is the accepted fallback; the disk fault goes unnamed. Not a finding |
| `.crd_zot_has_wal()` non-empty => uncheckpointed commits (R/zotero.R:33) | a fully backfilled, untruncated log | costs a copy only; size 0 or absent truly means no pending commit. Holds |
| `journal_mode == "delete"` and no `-wal` => log folded (R/zotero.R:149) | none: leaving WAL needs a full checkpoint on the sole connection | holds |
| a copy cred made => writable by cred (R/zotero.R:39, 145) | a source with owner-write off | **finding above** |
