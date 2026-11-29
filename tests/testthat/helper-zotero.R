# helper-zotero.R — a temporary Zotero database in the real schema
#
# The shipped toy database (inst/extdata/zotero.sqlite) holds three items in
# one library, which cannot reach any of the failures in cred#40: a key in two
# libraries, a trashed attachment or parent, several PDFs on one item, a
# collection name shared across libraries. This builds one that can.
#
# Columns are the subset of Zotero's own tables that cred reads, with Zotero's
# names. `zot_schema` is also what the shipped toy database is checked against
# (test-zotero.R), so the two cannot drift apart unnoticed.

zot_schema <- c(
  libraries = "CREATE TABLE libraries (libraryID INTEGER PRIMARY KEY, type TEXT NOT NULL)",
  groups = "CREATE TABLE groups (groupID INTEGER PRIMARY KEY, libraryID INT NOT NULL UNIQUE,
            name TEXT NOT NULL)",
  items = "CREATE TABLE items (itemID INTEGER PRIMARY KEY, itemTypeID INTEGER,
           dateAdded TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
           dateModified TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP, libraryID INTEGER,
           key TEXT NOT NULL, version INT NOT NULL DEFAULT 0)",
  fields = "CREATE TABLE fields (fieldID INTEGER PRIMARY KEY, fieldName TEXT NOT NULL)",
  itemData = "CREATE TABLE itemData (itemID INTEGER, fieldID INTEGER, valueID INTEGER)",
  # Untyped, as in Zotero: an empty result then comes back logical, not character.
  itemDataValues = "CREATE TABLE itemDataValues (valueID INTEGER PRIMARY KEY, value UNIQUE)",
  itemAttachments = "CREATE TABLE itemAttachments (itemID INTEGER PRIMARY KEY, parentItemID INT,
                     linkMode INT, contentType TEXT, path TEXT)",
  itemNotes = "CREATE TABLE itemNotes (itemID INTEGER PRIMARY KEY, parentItemID INT, note TEXT)",
  deletedItems = "CREATE TABLE deletedItems (itemID INTEGER PRIMARY KEY,
                  dateDeleted DEFAULT CURRENT_TIMESTAMP NOT NULL)",
  collections = "CREATE TABLE collections (collectionID INTEGER PRIMARY KEY,
                 collectionName TEXT NOT NULL, parentCollectionID INT DEFAULT NULL,
                 libraryID INT NOT NULL, key TEXT NOT NULL)",
  collectionItems = "CREATE TABLE collectionItems (collectionID INT NOT NULL, itemID INT NOT NULL,
                     orderIndex INT NOT NULL DEFAULT 0)",
  deletedCollections = "CREATE TABLE deletedCollections (collectionID INTEGER PRIMARY KEY,
                        dateDeleted DEFAULT CURRENT_TIMESTAMP NOT NULL)"
)

zot_pdf <- "application/pdf"

#' Build the cred#40 fixture
#'
#' Libraries: 1 is "My Library"; 5 is the group "Central" (groupID 4733734);
#' 7 is the group "Satellite" (groupID 5). Satellite's groupID equals Central's
#' libraryID on purpose, so `library = 5` resolving by libraryID instead of
#' groupID picks the wrong library.
#'
#' @return Path to a Zotero data directory holding `zotero.sqlite` and
#'   `storage/`, removed when the calling test ends.
zot_fixture <- function(env = parent.frame()) {
  dir <- withr::local_tempdir(.local_envir = env)
  storage <- file.path(dir, "storage")
  con <- DBI::dbConnect(RSQLite::SQLite(), file.path(dir, "zotero.sqlite"))
  on.exit(DBI::dbDisconnect(con), add = TRUE)

  for (ddl in zot_schema) DBI::dbExecute(con, ddl)
  run <- function(sql, ...) {
    params <- list(...)
    if (length(params)) DBI::dbExecute(con, sql, params = params) else DBI::dbExecute(con, sql)
  }

  fields <- c("citationKey", "title", "abstractNote", "url")
  for (i in seq_along(fields)) run("INSERT INTO fields VALUES (?, ?)", i, fields[i])
  # Library 9 is an RSS feed: no groups row, and not My Library.
  run("INSERT INTO libraries VALUES (1, 'user'), (5, 'group'), (7, 'group'), (9, 'feed')")
  run("INSERT INTO groups VALUES (4733734, 5, 'Central'), (5, 7, 'Satellite')")

  # Zotero stores each distinct value once and shares its valueID.
  set_field <- function(item_id, field, value) {
    if (is.null(value)) return(invisible())
    vid <- DBI::dbGetQuery(con, "SELECT valueID FROM itemDataValues WHERE value = ?",
                           params = list(value))$valueID
    if (length(vid) == 0L) {
      run("INSERT INTO itemDataValues (value) VALUES (?)", value)
      vid <- DBI::dbGetQuery(con, "SELECT last_insert_rowid() AS id")$id
    }
    run("INSERT INTO itemData VALUES (?, ?, ?)", item_id, match(field, fields), vid)
  }
  # `version` is the library's sync counter at the item's last synced change;
  # `modified` its dateModified. Fixed, so nothing depends on the clock.
  item <- function(id, lib, key = NULL, title = NULL, url = NULL, abstract = NULL,
                   added = "2020-01-01 00:00:00", version = id, modified = "2021-01-01 00:00:00") {
    run("INSERT INTO items (itemID, itemTypeID, dateAdded, dateModified, libraryID, key, version)
         VALUES (?, 2, ?, ?, ?, ?, ?)", id, added, modified, lib, sprintf("ITEM%04d", id), version)
    set_field(id, "citationKey", key)
    set_field(id, "title", title)
    set_field(id, "url", url)
    set_field(id, "abstractNote", abstract)
  }
  # `bytes` is the file content; two attachments given the same bytes are
  # byte-identical copies. `parent = NA` is a standalone attachment.
  attach <- function(id, parent, lib, file, added = "2020-01-01 00:00:00", url = NULL,
                     content_type = zot_pdf, bytes = file, link_mode = 1L) {
    att_key <- sprintf("ATT%05d", id)
    run("INSERT INTO items (itemID, itemTypeID, dateAdded, dateModified, libraryID, key, version)
         VALUES (?, 3, ?, ?, ?, ?, ?)", id, added, added, lib, att_key, id)
    run("INSERT INTO itemAttachments VALUES (?, ?, ?, ?, ?)",
        id, parent, link_mode, content_type, paste0("storage:", file))
    set_field(id, "url", url)
    dir.create(file.path(storage, att_key), recursive = TRUE, showWarnings = FALSE)
    writeLines(bytes, file.path(storage, att_key, file))
  }
  trash <- function(id) run("INSERT INTO deletedItems (itemID) VALUES (?)", id)

  # One key in two libraries. The personal attachment has the higher itemID,
  # so newest-itemID-wins takes it (the issue's hagen case).
  item(100, 1, "hagen2019Trend", abstract = "Personal copy abstract.")
  attach(151, 100, 1, "hagen_personal.pdf")
  item(110, 5, "hagen2019Trend", abstract = "Central copy abstract.")
  attach(111, 110, 5, "hagen_central.pdf")

  # The newest attachment is trashed (the issue's martins case).
  item(120, 5, "martins2022Spatial")
  attach(121, 120, 5, "martins_live.pdf", added = "2022-01-01 00:00:00")
  attach(129, 120, 5, "martins_trashed.pdf", added = "2023-01-01 00:00:00")
  trash(129)

  # Report and a newer appendix; the report's URL matches its parent's (the
  # issue's bottoms case).
  item(130, 5, "bottoms2023Critical", url = "https://example.org/report.pdf")
  attach(131, 130, 5, "bottoms_report.pdf", added = "2024-05-23 17:04:05",
         url = "https://example.org/report.pdf")
  attach(132, 130, 5, "bottoms_appendix1.pdf", added = "2024-05-23 17:06:18",
         url = "https://example.org/appendix1.pdf")

  # A trashed parent with a live attachment.
  item(140, 5, "gone2020Trashed")
  attach(141, 140, 5, "gone.pdf")
  trash(140)

  # Two byte-identical copies on one item.
  item(160, 5, "dup2018Copies")
  attach(161, 160, 5, "dup_a.pdf", bytes = "same bytes")
  attach(162, 160, 5, "dup_b.pdf", bytes = "same bytes", added = "2020-02-01 00:00:00")

  # Two live parents sharing one key inside one library.
  item(170, 1, "R-base")
  attach(171, 170, 1, "rbase_a.pdf")
  item(172, 1, "R-base")
  attach(173, 172, 1, "rbase_b.pdf")

  # Collection members that cannot be ingested.
  item(180, 5, title = "No citation key")
  attach(181, 180, 5, "nokey.pdf")
  item(190, 5, "nopdf2019Meta", title = "Metadata only")
  attach(195, NA, 5, "standalone.pdf")
  run("INSERT INTO items (itemID, itemTypeID, libraryID, key) VALUES (197, 28, 5, 'NOTE0197')")
  run("INSERT INTO itemNotes VALUES (197, NULL, 'a note')")

  # A linked URL is never a file, whatever its content type says.
  item(200, 5, "web2021Link")
  attach(201, 200, 5, "web.pdf", link_mode = 3L)

  # The attachment whose URL is the item's own wins over an older one.
  item(210, 5, "url2020Match", url = "https://example.org/main.pdf")
  attach(211, 210, 5, "url_older.pdf", added = "2020-01-01 00:00:00")
  attach(212, 210, 5, "url_main.pdf", added = "2021-01-01 00:00:00",
         url = "https://example.org/main.pdf")

  # Two attachments added in the same second: the lower itemID wins.
  item(220, 5, "tie2021Same")
  attach(222, 220, 5, "tie_second.pdf", added = "2021-06-01 12:00:00")
  attach(221, 220, 5, "tie_first.pdf", added = "2021-06-01 12:00:00")

  # The item has no URL. Zotero compares against "" then, so the attachment
  # that has a URL sorts ahead of an older one that has none.
  item(230, 5, "nourl2019Parent")
  attach(231, 230, 5, "nourl_older.pdf", added = "2019-01-01 00:00:00")
  attach(232, 230, 5, "nourl_withurl.pdf", added = "2019-06-01 00:00:00",
         url = "https://example.org/any.pdf")

  # "species" exists in two libraries; "old" is trashed.
  run("INSERT INTO collections VALUES (1, 'species', NULL, 5, 'COLL0001'),
                                     (2, 'species', NULL, 1, 'COLL0002'),
                                     (3, 'old', NULL, 5, 'COLL0003')")
  for (id in c(110, 120, 130, 140, 160, 180, 190, 195, 197, 200)) {
    run("INSERT INTO collectionItems (collectionID, itemID) VALUES (1, ?)", id)
  }
  run("INSERT INTO collectionItems (collectionID, itemID) VALUES (2, 100)")
  run("INSERT INTO collectionItems (collectionID, itemID) VALUES (3, 120)")
  run("INSERT INTO deletedCollections (collectionID) VALUES (3)")
  # "project" holds nothing itself; its subcollection "sub" holds martins.
  run("INSERT INTO collections VALUES (4, 'project', NULL, 5, 'COLL0004'),
                                     (5, 'sub', 4, 5, 'COLL0005')")
  run("INSERT INTO collectionItems (collectionID, itemID) VALUES (5, 120)")

  dir
}

#' Storage path of a fixture attachment
zot_att_path <- function(dir, id, file) {
  file.path(dir, "storage", sprintf("ATT%05d", id), file)
}

#' Put a fixture database in WAL mode and commit one item to the log only
#'
#' Zotero 10 keeps `zotero.sqlite` in WAL mode (#45). The fixture is switched
#' to WAL, checkpointed, and then given one more item, "wal2026Synced" in
#' Central with the abstract "Synced abstract." and the attachment
#' ATT00301/wal_synced.pdf, whose commit stays in
#' `zotero.sqlite-wal`: an immutable reader of the main file does not see it.
#' The writer stays open until the calling test ends, because closing the last
#' connection checkpoints the log away.
#'
#' @param dir A directory from [zot_fixture()].
#' @return `dir`, invisibly.
zot_wal <- function(dir, env = parent.frame()) {
  con <- DBI::dbConnect(RSQLite::SQLite(), file.path(dir, "zotero.sqlite"))
  withr::defer(DBI::dbDisconnect(con), envir = env)
  DBI::dbGetQuery(con, "PRAGMA journal_mode = WAL")
  DBI::dbGetQuery(con, "PRAGMA wal_autocheckpoint = 0")
  DBI::dbGetQuery(con, "PRAGMA wal_checkpoint(TRUNCATE)")
  run <- function(sql, ...) {
    params <- list(...)
    if (length(params)) DBI::dbExecute(con, sql, params = params) else DBI::dbExecute(con, sql)
  }
  run("INSERT INTO items (itemID, itemTypeID, libraryID, key) VALUES (300, 2, 5, 'ITEM0300')")
  run("INSERT INTO itemDataValues (value) VALUES ('wal2026Synced')")
  vid <- DBI::dbGetQuery(con, "SELECT last_insert_rowid() AS id")$id
  run("INSERT INTO itemData VALUES (300, 1, ?)", vid)
  run("INSERT INTO itemDataValues (value) VALUES ('Synced abstract.')")
  vid <- DBI::dbGetQuery(con, "SELECT last_insert_rowid() AS id")$id
  run("INSERT INTO itemData VALUES (300, 3, ?)", vid)
  run("INSERT INTO items (itemID, itemTypeID, libraryID, key) VALUES (301, 3, 5, 'ATT00301')")
  run("INSERT INTO itemAttachments VALUES (301, 300, 1, ?, 'storage:wal_synced.pdf')", zot_pdf)
  dir.create(file.path(dir, "storage", "ATT00301"), recursive = TRUE)
  writeLines("synced", file.path(dir, "storage", "ATT00301", "wal_synced.pdf"))
  invisible(dir)
}

#' The snapshot directories in the session's tempdir
zot_snapshots <- function() {
  list.files(tempdir(), pattern = "^cred-zotero-snapshot-")
}
