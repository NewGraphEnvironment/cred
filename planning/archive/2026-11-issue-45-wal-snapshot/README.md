# #45: WAL-safe Zotero read

Split out of backlog move 3 (#60) at the owner's word on 2026-11-28, after its plan review: the
read stands alone, and a downstream corpus repo was waiting on it. The move's planning files stay
on its own branch, `60-backlog-move-3-store-identity-pages-and`. This directory holds this pull
request's code-check rounds.

## Outcome

Zotero 10 keeps `zotero.sqlite` in WAL mode, and cred's `mode=ro&immutable=1` read never looked
at `zotero.sqlite-wal`, so commits not yet checkpointed were invisible. `crd_zot_snapshot()`
copies the database and its log, keeps the pair only if neither file's size and modification time
held across the copy (three tries), folds the log into the copy and leaves it in rollback-journal
mode. Every cred Zotero read takes one when a non-empty `-wal` sits beside the database, and
removes it on disconnect, only when it made it (a registry, not the path: code-check round 1).
A search's citation keys fall back to the last checkpoint, with a warning, when Zotero writes
through every attempt.

## Measurement

On the live database of one machine, 2026-11-28, with a 98,912-byte `-wal`:

- A plain `mode=ro` read of the live file fails with "database is locked": Zotero holds it
  exclusively. A copy is the only way to read the log.
- Snapshot against immutable read, over nine queries: eight agree, and `max(libraries.lastSync)`
  reads 1795929394 in the snapshot against 1795913892 immutable. The log held a newer sync
  stamp, which only the snapshot sees. Items, item data and the trash had no change in the log
  that day.
- The snapshot of a 28 MB database took under 0.1 s.

## Evidence

`tests/testthat/test-zotero.R`, the WAL section: the issue's reprex as a fixture (`zot_wal()` in
`helper-zotero.R`), whose writer stays open so the log is not checkpointed away. With
`.crd_zot_has_wal()` forced to FALSE, the two read tests go red; with the round 1 disconnect
restored, the ownership test does.

## Code check

`/code-check branch`, four rounds, files `review-round1.md` to `review-round4.md` here.

| Round | Findings | Fixed | Accepted | Inside previous fix? |
|-------|----------|-------|----------|----------------------|
| 1 | 1 | 1 | 0 | — |
| 2 | 1 | 1 | 0 | n |
| 3 | 1 | 1 | 0 | n |
| 4 | 0 | 0 | 0 | n |

1. A snapshot was removed on disconnect by its directory's name and place, which a caller's own
   `crd_zot_snapshot()` shares: now a registry of the copies `.crd_zot_connect()` made.
2. A copy that failed (a full disk, a permission) was retried and reported as Zotero writing:
   now `cred_zot_snapshot_copy`, at once, when the files held still.
3. The copy took a read-only source's mode, so the log could not be folded in: now
   `copy.mode = FALSE`, and a failed fold closes its connection and stops as
   `cred_zot_snapshot_fold`.

Round 3 named the mechanism the three share: a cause, an owner or a property inferred from an
outcome more than one state produces. Round 4 checked the three fixes against it and enumerated
the remaining inferences (in its file): clean. Ended on a clean round with no finding inside a
fix.
