# Zotero's SQLite database: what cred relies on

**Verified:** 2026-10-30; the WAL and version sections 2026-11-28 · **Issues:** #40, #45, #53 · **Produced by:** read-only queries on a copy of a
live `zotero.sqlite` (7 libraries), and Zotero's source (`chrome/content/zotero/xpcom/data/item.js`, main at
`661843b03f`).

## Libraries

- `libraries.type` is `user`, `group` or `feed`. A feed has no `groups` row, the same as My
  Library, so "has no group" does not mean My Library; select `type = 'user'`.
- `libraryID` is a row number in one machine's database. A group's portable identity is
  `groups.groupID` (the number in `zotero.org/groups/<groupID>`) or its name. `groups.name` has
  no UNIQUE constraint.

## Keys, values and the trash

- Better BibTeX stores citation keys as the `citationKey` field. A key is unique within a library
  at best. In the measured database, 331 keys sat in more than one library, and 52 were shared by two
  live items within one library.
- `itemDataValues.value` has no declared type (`value UNIQUE`), so through RSQLite an empty
  or all-NULL result comes back logical. Each distinct value is stored once and its `valueID`
  is shared.
- The trash is `deletedItems` (items and attachments, independently) and `deletedCollections`.
  A trashed parent can keep a live attachment, and the reverse.
- Collection names repeat within a library as well as across libraries. `parentCollectionID`
  gives the path. A collection's subcollection members are not its members.

## The write-ahead log (Zotero 10)

**Verified:** 2026-11-28 · **Issue:** #45 · **Produced by:** read-only probes of one live
database and `tests/testthat/test-zotero.R`'s WAL fixture.

- Zotero 10 keeps `zotero.sqlite` in WAL mode: header bytes 18-19 read `02 02` (`01 01` is a
  rollback journal), and a `zotero.sqlite-wal` sits beside it while Zotero runs. A commit lands
  in the log and reaches the main file at a checkpoint, which Zotero runs when it closes.
- An `immutable=1` read never looks at the log, so it sees the library as of the last
  checkpoint, without error, and `PRAGMA quick_check` says `ok`. On the measured database it
  missed a newer `libraries.lastSync` that was held only in the log.
- A plain `mode=ro` read of the live file is refused, "database is locked": Zotero holds it
  exclusively. A copy of the database and its log together is the only way to read the log
  while Zotero runs. A copy of the main file alone has the immutable read's blind spot.
- A copy is consistent only if neither file changed while it was taken (size and modification
  time compared before and after). Folding the log into the copy (`wal_checkpoint(TRUNCATE)`,
  then `journal_mode = DELETE`) needs the copy to be writable, so it must not take a read-only
  source's file mode, and it leaves one ordinary file. A 28 MB database copied in under 0.1 s.

## Versions and modification times

**Verified:** 2026-11-28 · **Issue:** #53 · **Produced by:** read-only queries of one live
database.

- `items` carries `version`, `synced`, `dateModified` and `clientDateModified`; `libraries`
  carries its own `version`. `version` is a library's sync counter, so it compares only within
  one library, and Zotero's sync protocol sets it when a change is uploaded: an item edited here
  and not yet synced reads `synced = 0` (104 of 7,543 items in the measured database).
  `dateModified` is the item's last modification time, in UTC, as Zotero writes it.
- An item's identity is its `key` together with its library: `"user"` for My Library, the
  groupID for a group. `itemID` is a row number on one machine.

## Which attachment Zotero opens

`Zotero.Item.prototype.getBestAttachments`:

```sql
SELECT IA.itemID FROM itemAttachments IA NATURAL JOIN items I
LEFT JOIN itemData ID ON (IA.itemID=ID.itemID AND fieldID=<url>)
LEFT JOIN itemDataValues IDV ON (ID.valueID=IDV.valueID)
WHERE parentItemID=? AND linkMode NOT IN (3)            -- 3 = linked URL
AND IA.itemID NOT IN (SELECT itemID FROM deletedItems)
ORDER BY contentType='application/pdf' DESC, value=? DESC, dateAdded ASC
```

The `?` in the ORDER BY is the item's `getField('url')`, which is `''` when unset. Combined with
SQLite sorting NULL last under DESC, the URL step ranks the item's own URL first, then any other
URL, then no URL. `dateAdded` ties are common on bulk imports, so cred adds itemID as a final key.

`linkMode`: 0 imported file, 1 imported from URL, 2 linked file (path absolute, or
`attachments:` relative to a base directory held in `prefs.js`, not in the database), 3 linked URL.
