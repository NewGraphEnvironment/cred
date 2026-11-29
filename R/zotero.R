# zotero.R — Zotero SQLite lookup helpers

# Content types cred can read a source from.
.crd_zot_pdf  <- "application/pdf"
.crd_zot_docx <- "application/vnd.openxmlformats-officedocument.wordprocessingml.document"

# The default name of a snapshot directory.
.crd_zot_snapshot_prefix <- "cred-zotero-snapshot-"

# The snapshot files `.crd_zot_connect()` made and `.crd_zot_disconnect()` has
# not yet removed, by path. Ownership is recorded here, not read from a path:
# a snapshot a caller took with crd_zot_snapshot() has the same name and place,
# and is the caller's to remove.
.crd_zot_owned <- new.env(parent = emptyenv())

#' The path of `zotero.sqlite` in a Zotero data directory, which must exist
#' @noRd
.crd_zot_db_path <- function(zotero_dir) {
  zotero_dir <- path.expand(zotero_dir)
  if (!dir.exists(zotero_dir)) {
    stop("Zotero directory not found: ", zotero_dir, call. = FALSE)
  }
  db_path <- file.path(zotero_dir, "zotero.sqlite")
  if (!file.exists(db_path)) {
    stop("zotero.sqlite not found in: ", zotero_dir, call. = FALSE)
  }
  db_path
}

#' Whether a non-empty write-ahead log sits beside a database
#' @noRd
.crd_zot_has_wal <- function(db_path) {
  isTRUE(file.size(paste0(db_path, "-wal")) > 0)
}

#' Copy files, one call per snapshot attempt (a seam for the tests)
#' @noRd
.crd_zot_copy_files <- function(from, to_dir) {
  # Not the source's mode: the copy is cred's, and folding the log writes it.
  all(file.copy(from, to_dir, overwrite = TRUE, copy.mode = FALSE, copy.date = TRUE))
}

#' Take a consistent copy of a live Zotero database
#'
#' Zotero 10 keeps `zotero.sqlite` in write-ahead-log (WAL) mode: a commit goes
#' to `zotero.sqlite-wal` and reaches the main file only when Zotero
#' checkpoints it, which it does when it closes. A reader that opens the main
#' file alone, as an `immutable` read does, sees the library as it was at the
#' last checkpoint, without saying so: items and attachments a sync has just
#' brought in are not there.
#'
#' `crd_zot_snapshot()` copies the database and its log together, keeps the
#' pair only when neither file changed while it was copied (Zotero writing
#' mid-copy would leave a log that does not match its database), and then
#' folds the log into the copy, so what it returns is one ordinary database
#' file holding every committed change. Zotero is never locked: only the copy
#' is opened.
#'
#' cred's own Zotero reads ([crd_zot_src_lookup()], [crd_zot_abstract_lookup()],
#' [crd_store_build()], [crd_store_update()], [crd_store_check()] and the
#' citation keys [crd_search()] names) take a snapshot like this whenever a
#' log with commits in it sits beside the database. Call it yourself to read
#' Zotero from your own code.
#'
#' @param zotero_dir `character(1)` path to the Zotero data directory.
#'   Default `"~/Zotero"`.
#' @param dest `character(1)` a directory, which must not exist yet, to write
#'   the copy into. Default a new temporary directory.
#' @param tries `integer(1)` copies to attempt before giving up while Zotero
#'   keeps writing. Default `3L`.
#' @return `character(1)` the path of the copied `zotero.sqlite`. Remove
#'   `dirname()` of it when done. Stops with a `cred_zot_snapshot_unstable`
#'   error when the database changed during every attempt, and with a
#'   `cred_zot_snapshot_copy` error when the copy itself failed (a full disk,
#'   a file it cannot read).
#' @export
#' @examples
#' toy <- system.file("extdata", package = "cred")
#' snap <- crd_zot_snapshot(toy)
#' con <- RSQLite::dbConnect(RSQLite::SQLite(), snap)
#' RSQLite::dbGetQuery(con, "SELECT count(*) AS items FROM items")
#' RSQLite::dbDisconnect(con)
#' unlink(dirname(snap), recursive = TRUE)
crd_zot_snapshot <- function(zotero_dir = "~/Zotero",
                             dest = tempfile(.crd_zot_snapshot_prefix),
                             tries = 3L) {
  chk::chk_string(zotero_dir)
  chk::chk_string(dest)
  chk::chk_whole_number(tries)
  chk::chk_gte(tries, 1)
  db_path <- .crd_zot_db_path(zotero_dir)
  if (file.exists(dest)) stop("`dest` already exists: ", dest, call. = FALSE)
  if (!dir.create(dest, recursive = TRUE)) stop("Could not create ", dest, call. = FALSE)
  done <- FALSE
  on.exit(if (!done) unlink(dest, recursive = TRUE), add = TRUE)

  pair <- c(db_path, paste0(db_path, "-wal"))
  # Size and modification time of both files; a missing log reads as NA, so a
  # log that appears or goes during the copy is a change too.
  state <- function() {
    info <- file.info(pair, extra_cols = FALSE)
    paste(info$size, format(info$mtime, "%Y-%m-%d %H:%M:%OS6"))
  }
  copy <- file.path(dest, "zotero.sqlite")
  stable <- FALSE
  for (i in seq_len(tries)) {
    before <- state()
    from <- pair[file.exists(pair)]
    why <- character()
    ok <- withCallingHandlers(
      .crd_zot_copy_files(from, dest),
      warning = function(w) {
        why <<- c(why, conditionMessage(w))
        invokeRestart("muffleWarning")
      }
    )
    changed <- !identical(state(), before)
    # Files that held still and a copy that failed is the copy's fault (a full
    # disk, a permission), which waiting for Zotero cannot fix.
    if (!ok && !changed) {
      rlang::abort(
        paste0("Could not copy zotero.sqlite", if (length(from) > 1L) " and its log",
               " to ", dest, ".",
               if (length(why)) paste0("\n  ", paste(unique(why), collapse = "\n  "))),
        class = "cred_zot_snapshot_copy"
      )
    }
    if (ok && !changed) {
      stable <- TRUE
      break
    }
    unlink(file.path(dest, basename(pair)))
    if (i < tries) Sys.sleep(0.5)
  }
  if (!stable) {
    rlang::abort(
      paste0("zotero.sqlite changed while it was copied, on each of ", tries, " attempts, so no ",
             "consistent copy could be taken.\n",
             "  Zotero is writing to it, perhaps syncing. Retry once it settles, or quit Zotero."),
      class = "cred_zot_snapshot_unstable"
    )
  }

  # Fold the log into the copy and leave it in rollback-journal mode, so the
  # copy is one self-contained file any reader, immutable or not, sees whole.
  con <- RSQLite::dbConnect(RSQLite::SQLite(), copy)
  mode <- tryCatch({
    RSQLite::dbGetQuery(con, "PRAGMA wal_checkpoint(TRUNCATE)")
    RSQLite::dbGetQuery(con, "PRAGMA journal_mode = DELETE")[[1L]]
  }, error = function(e) e, finally = RSQLite::dbDisconnect(con))
  why <- if (inherits(mode, "error")) conditionMessage(mode) else
    if (!identical(tolower(mode), "delete")) paste0("journal mode stayed ", mode) else
      if (file.exists(paste0(copy, "-wal"))) "a log was left beside the copy"
  if (!is.null(why)) {
    rlang::abort(paste0("Could not fold the write-ahead log into the copy of zotero.sqlite: ", why),
                 class = "cred_zot_snapshot_fold")
  }
  done <- TRUE
  copy
}

#' Open the Zotero database read-only
#'
#' Uses the `immutable=1` URI so a running Zotero is never locked out. When a
#' write-ahead log with commits in it sits beside the database, an immutable
#' read would miss them (#45), so a snapshot is opened instead
#' ([crd_zot_snapshot()]).
#'
#' @param zotero_dir `character(1)` Zotero data directory.
#' @return A DBI connection. The caller disconnects it with
#'   [.crd_zot_disconnect()], which removes a snapshot.
#' @noRd
.crd_zot_connect <- function(zotero_dir) {
  db_path <- .crd_zot_db_path(zotero_dir)
  if (.crd_zot_has_wal(db_path)) {
    db_path <- crd_zot_snapshot(zotero_dir)
    assign(db_path, TRUE, envir = .crd_zot_owned)
  }
  RSQLite::dbConnect(RSQLite::SQLite(), paste0("file:", db_path, "?mode=ro&immutable=1"))
}

#' Close a connection from `.crd_zot_connect()`, and remove its snapshot
#'
#' @param con A connection from [.crd_zot_connect()].
#' @return `NULL`, invisibly.
#' @noRd
.crd_zot_disconnect <- function(con) {
  path <- sub("[?].*$", "", sub("^file:", "", con@dbname))
  RSQLite::dbDisconnect(con)
  if (exists(path, envir = .crd_zot_owned, inherits = FALSE)) {
    rm(list = path, envir = .crd_zot_owned)
    unlink(dirname(path), recursive = TRUE)
  }
  invisible(NULL)
}

#' The libraries in a Zotero database, labelled for messages
#'
#' @param con A connection from [.crd_zot_connect()].
#' @return A `data.frame` with `library_id` (Zotero's internal, machine-local
#'   id), `type` (`"user"`, `"group"`, or `"feed"` for an RSS feed, which has
#'   no `groups` row either), `group_id` (`NA` unless a group), `name` and
#'   `label`.
#' @noRd
.crd_zot_libraries <- function(con) {
  libs <- RSQLite::dbGetQuery(con, "
    SELECT l.libraryID AS library_id, l.type AS type, g.groupID AS group_id, g.name AS name
    FROM libraries l
    LEFT JOIN groups g ON g.libraryID = l.libraryID
    ORDER BY l.type <> 'user', g.name, g.groupID, l.libraryID
  ")
  libs$label <- ifelse(libs$type == "user", "My Library",
                       ifelse(is.na(libs$group_id), paste0(libs$type, " ", libs$library_id),
                              paste0(libs$name, " (", libs$group_id, ")")))
  libs
}

#' Resolve a `library` argument to Zotero's internal library id
#'
#' A caller names a library the way it is named on every machine: `"user"` for
#' My Library, or a group by its name or its groupID. Zotero's own `libraryID`
#' is a row number in one machine's database, so it is refused rather than
#' guessed at — a number that is only a `libraryID` here would name a different
#' library, or none, somewhere else.
#'
#' @param con A connection from [.crd_zot_connect()].
#' @param library `NULL`, `"user"`, a group name, or a groupID (number or
#'   string of digits).
#' @return `NULL` for every library, otherwise one internal library id.
#' @noRd
.crd_zot_library <- function(con, library) {
  if (is.null(library)) return(NULL)
  libs <- .crd_zot_libraries(con)
  bad <- function(why) {
    stop("Zotero library ", why, ".\n",
         "  Pass `library` as \"user\" (My Library), a group name, or a groupID. Groups here: ",
         paste(libs$label[!is.na(libs$group_id)], collapse = ", "), call. = FALSE)
  }
  if (length(library) != 1L || is.na(library) ||
      !(is.character(library) || is.numeric(library))) {
    bad("must be a single name or number")
  }
  if (identical(library, "user")) {
    # By type, not by "has no group": a feed has no group either.
    id <- libs$library_id[libs$type == "user"]
    if (length(id) != 1L) bad(paste0("\"user\" matches ", length(id), " libraries"))
    return(id)
  }

  if (is.numeric(library) || grepl("^[0-9]+$", library)) {
    id <- libs$library_id[libs$group_id %in% as.numeric(library)]
    if (length(id) == 1L) return(id)
    if (as.numeric(library) %in% libs$library_id) {
      bad(paste0(library, " is not a groupID; it is Zotero's internal libraryID here, ",
                 "which differs between machines"))
    }
    bad(paste0("with groupID ", library, " not found"))
  }

  id <- libs$library_id[libs$name %in% library]
  if (length(id) > 1L) bad(paste0("name \"", library, "\" is shared by ", length(id),
                                  " groups; pass the groupID"))
  if (length(id) == 0L) bad(paste0("\"", library, "\" not found"))
  id
}

#' The live items carrying each citation key, one item per resolvable key
#'
#' A citation key is unique within a library, not across them, and even within
#' one library two items can share a key that was set by hand. Rather than pick
#' one, a key matching more than one live item is left unresolved and named in
#' a warning; so is a key that exists only outside the library asked for.
#' Trashed items are never matched.
#'
#' @param con A connection from [.crd_zot_connect()].
#' @param keys `character` citation keys, non-empty.
#' @param lib_id Internal library id from [.crd_zot_library()], or `NULL`.
#' @return A `list`: `items` (`citation_key`, `item_id`, `item_key`, one row
#'   per resolved key) and `unresolved` (the keys warned about).
#' @noRd
.crd_zot_resolve_keys <- function(con, keys, lib_id) {
  hits <- RSQLite::dbGetQuery(con, sprintf("
    SELECT CAST(idv.value AS TEXT) AS citation_key, i.itemID AS item_id,
           i.key AS item_key, i.libraryID AS library_id
    FROM items i
    JOIN itemData       id  ON id.itemID  = i.itemID
    JOIN itemDataValues idv ON idv.valueID = id.valueID
    JOIN fields         f   ON f.fieldID  = id.fieldID
    WHERE f.fieldName = 'citationKey'
    AND   idv.value IN (%s)
    AND   i.itemID NOT IN (SELECT itemID FROM deletedItems)
    ORDER BY idv.value, i.itemID
  ", paste(rep("?", length(keys)), collapse = ", ")), params = as.list(keys))
  # itemDataValues.value has no declared type, so an empty result comes back
  # logical rather than character.
  hits$citation_key <- as.character(hits$citation_key)

  libs <- .crd_zot_libraries(con)
  label <- function(ids) {
    paste(libs$label[match(sort(unique(ids)), libs$library_id)], collapse = ", ")
  }

  elsewhere <- character()
  if (!is.null(lib_id)) {
    elsewhere <- setdiff(hits$citation_key, hits$citation_key[hits$library_id == lib_id])
    if (length(elsewhere) > 0L) {
      lines <- vapply(elsewhere, function(k) {
        paste0("  ", k, ": in ", label(hits$library_id[hits$citation_key == k]))
      }, character(1L))
      rlang::warn(paste0("Not in Zotero library ", label(lib_id),
                         ", only in another, so left unresolved:\n",
                         paste(lines, collapse = "\n")),
                  class = "cred_zot_elsewhere")
    }
    hits <- hits[hits$library_id == lib_id, , drop = FALSE]
  }

  n <- table(hits$citation_key)
  ambiguous <- names(n)[n > 1L]
  if (length(ambiguous) > 0L) {
    lines <- vapply(ambiguous, function(k) {
      ids <- hits$library_id[hits$citation_key == k]
      # The remedy differs: naming a library separates libraries, but only
      # fixing the key in Zotero separates two items inside one.
      where <- if (length(unique(ids)) > 1L) {
        paste0("in more than one library (", label(ids), "); pass `library`, ",
               "or set options(cred.zotero_library = )")
      } else {
        paste0("on ", length(ids), " items in ", label(ids), "; give one of them a ",
               "different citation key in Zotero")
      }
      paste0("  ", k, ": ", where)
    }, character(1L))
    rlang::warn(paste0("Left unresolved, because each matches more than one Zotero item:\n",
                       paste(lines, collapse = "\n")),
                class = "cred_zot_ambiguous")
  }

  items <- hits[!hits$citation_key %in% ambiguous, c("citation_key", "item_id", "item_key")]
  list(items = items, unresolved = c(elsewhere, ambiguous))
}

#' Name a Zotero library the way the `library` argument does
#'
#' `"user"` for My Library, a group's groupID as text, and `NA` for a library
#' with neither (an RSS feed), whose only id is machine-local.
#'
#' @param type,group_id `libraries.type` and `groups.groupID`, parallel.
#' @return `character`, parallel.
#' @noRd
.crd_zot_library_name <- function(type, group_id) {
  out <- rep(NA_character_, length(type))
  out[type %in% "user"] <- "user"
  grp <- !is.na(group_id)
  out[grp] <- format(group_id[grp], scientific = FALSE, trim = TRUE)
  out
}

#' The portable identity of some Zotero items
#'
#' A Zotero key names an item within one library only, so an item is its key
#' together with its library, named as [.crd_zot_library_name()] names it.
#' `item_version` is `items.version`, the library's sync counter at the item's
#' last synced change: an edit not yet synced leaves it where it was.
#' `item_modified` is `items.dateModified` (UTC, as Zotero writes it), which
#' any edit moves.
#'
#' @param con A connection from [.crd_zot_connect()].
#' @param item_ids `integer` item ids.
#' @return A `data.frame`: `item_id`, `item_key`, `library`, `item_version`,
#'   `item_modified`, one row per item found.
#' @noRd
.crd_zot_identity <- function(con, item_ids) {
  item_ids <- unique(item_ids[!is.na(item_ids)])
  if (length(item_ids) == 0L) {
    return(data.frame(item_id = integer(), item_key = character(), library = character(),
                      item_version = integer(), item_modified = character()))
  }
  rows <- RSQLite::dbGetQuery(con, sprintf("
    SELECT i.itemID AS item_id, i.key AS item_key, l.type AS type, g.groupID AS group_id,
           i.version AS item_version, i.dateModified AS item_modified
    FROM items i
    JOIN libraries l ON l.libraryID = i.libraryID
    LEFT JOIN groups g ON g.libraryID = i.libraryID
    WHERE i.itemID IN (%s)
  ", paste(rep("?", length(item_ids)), collapse = ", ")), params = as.list(item_ids))
  data.frame(item_id = rows$item_id, item_key = rows$item_key,
             library = .crd_zot_library_name(rows$type, rows$group_id),
             item_version = as.integer(rows$item_version),
             item_modified = as.character(rows$item_modified))
}

#' Every live attachment of some items, in Zotero's own order of preference
#'
#' The order is Zotero's "best attachment" rule
#' (`Zotero.Item.prototype.getBestAttachments`): PDF first, then by URL (an
#' attachment whose URL is the item's own, then one with any other URL, then
#' one with none), then the oldest — and, since `dateAdded`
#' ties are common on bulk imports, the lowest itemID last so the pick is
#' deterministic. Trashed attachments and linked URLs, which are not files, are
#' excluded as Zotero excludes them. Zotero compares against the item's URL as
#' `getField("url")` returns it, `""` when unset, so the `COALESCE` is part of
#' the rule: with no item URL, an attachment that has a URL still sorts first.
#'
#' @param con A connection from [.crd_zot_connect()].
#' @param item_ids `integer` parent item ids.
#' @param content_types `character` content types to keep.
#' @param zotero_dir `character(1)` Zotero data directory, for `src_path`.
#' @return A `data.frame`, one row per attachment: `item_id`,
#'   `attachment_key`, `content_type`, `src_path`, `exists`.
#' @noRd
.crd_zot_attachments <- function(con, item_ids, content_types, zotero_dir) {
  if (length(item_ids) == 0L) {
    return(data.frame(item_id = integer(), attachment_key = character(),
                      content_type = character(), src_path = character(),
                      exists = logical()))
  }
  url <- "(SELECT d.itemID, v.value FROM itemData d
           JOIN itemDataValues v ON v.valueID = d.valueID
           JOIN fields ff ON ff.fieldID = d.fieldID WHERE ff.fieldName = 'url')"
  att <- RSQLite::dbGetQuery(con, sprintf("
    SELECT ia.parentItemID AS item_id,
           att.key         AS attachment_key,
           ia.contentType  AS content_type,
           ia.path         AS attachment_path
    FROM itemAttachments ia
    JOIN items att ON att.itemID = ia.itemID
    LEFT JOIN %s aurl ON aurl.itemID = ia.itemID
    LEFT JOIN %s purl ON purl.itemID = ia.parentItemID
    WHERE ia.parentItemID IN (%s)
    AND   ia.itemID NOT IN (SELECT itemID FROM deletedItems)
    AND   (ia.linkMode IS NULL OR ia.linkMode <> 3)
    AND   ia.contentType IN (%s)
    ORDER BY ia.parentItemID,
             ia.contentType = 'application/pdf' DESC,
             aurl.value = COALESCE(purl.value, '') DESC,
             att.dateAdded ASC,
             att.itemID ASC
  ", url, url, paste(rep("?", length(item_ids)), collapse = ", "),
     paste(rep("?", length(content_types)), collapse = ", ")),
  params = c(as.list(item_ids), as.list(content_types)))

  att$src_path <- .crd_zot_src_path(att$attachment_path, att$attachment_key, zotero_dir)
  att$exists <- !is.na(att$src_path) & file.exists(att$src_path)
  att[, c("item_id", "attachment_key", "content_type", "src_path", "exists")]
}

#' Turn a Zotero attachment path into a file path
#'
#' `storage:FILE` is a file Zotero holds under `storage/<attachment key>/`.
#' Anything else is a linked file, taken as a path on this machine.
#'
#' @noRd
.crd_zot_src_path <- function(path, attachment_key, zotero_dir) {
  storage_dir <- file.path(path.expand(zotero_dir), "storage")
  out <- rep(NA_character_, length(path))
  stored <- !is.na(path) & startsWith(path, "storage:")
  out[stored] <- file.path(storage_dir, attachment_key[stored], sub("^storage:", "", path[stored]))
  linked <- !is.na(path) & !stored
  out[linked] <- path.expand(path[linked])
  out
}

#' Resolve citation keys to source file paths via Zotero SQLite
#'
#' Queries the local Zotero SQLite database to find a PDF or Word document
#' attachment for each of a vector of Better BibTeX citation keys. Returns a
#' tibble suitable for passing to [crd_aud_verify_all()].
#'
#' A citation key is unique within a Zotero library, not across libraries, so
#' the same key can name different works in My Library and a group library.
#' Name the library with `library`, or once per session with
#' `options(cred.zotero_library = )`. With neither, every library is searched,
#' and a key found in more than one is left unresolved with a warning rather
#' than taken from whichever happens to come first. A key shared by two live
#' items within one library is treated the same way.
#'
#' Trashed items and trashed attachments are never used.
#'
#' When an item has several attachments, the one taken is the one Zotero itself
#' opens: a PDF before a Word document, then by URL (the attachment whose URL
#' is the item's own, then one with any URL, then one with none), then the
#' oldest. If that file is not on disk the next one is taken. A message names
#' the file taken and the ones left out.
#'
#' The database is opened read-only, so a running Zotero is never locked.
#' Commits a sync made that Zotero has not yet written into the database file
#' are read too; see [crd_zot_snapshot()].
#'
#' @param citation_keys `character` vector of BBT citation keys to resolve.
#'   `NA` values are silently dropped.
#' @param zotero_dir `character(1)` path to the Zotero data directory.
#'   Default `"~/Zotero"`.
#' @param library The Zotero library to resolve keys in: `"user"` for My
#'   Library, or a group's name or groupID (as in its URL,
#'   `zotero.org/groups/<groupID>`). Zotero's internal `libraryID` is not
#'   accepted: it differs between machines. Default
#'   `getOption("cred.zotero_library")`; `NULL` searches every library.
#' @return A [tibble][tibble::tibble] with columns:
#'   - `citation_key` (`character`) — the input key.
#'   - `src_path` (`character`) — absolute path to the attachment file.
#'   - `src_type` (`character`) — `"docx"` or `"pdf"`.
#'
#'   Only rows where an attachment was found and the file exists on disk are
#'   returned. A warning is issued for keys with no resolvable attachment.
#' @export
#' @examples
#' # The toy library shipped with cred holds its items in My Library
#' toy <- system.file("extdata", package = "cred")
#' crd_zot_src_lookup(
#'   c("smith2020SalmonHabitat", "jones2019BeaverEcology"),
#'   zotero_dir = toy, library = "user"
#' )
crd_zot_src_lookup <- function(citation_keys, zotero_dir = "~/Zotero",
                               library = getOption("cred.zotero_library")) {
  chk::chk_character(citation_keys)
  chk::chk_string(zotero_dir)

  con <- .crd_zot_connect(zotero_dir)
  on.exit(.crd_zot_disconnect(con), add = TRUE)
  lib_id <- .crd_zot_library(con, library)

  empty <- tibble::tibble(citation_key = character(), src_path = character(),
                          src_type = character())
  keys <- unique(citation_keys[!is.na(citation_keys)])
  if (length(keys) == 0L) return(empty)

  resolved <- .crd_zot_resolve_keys(con, keys, lib_id)
  items <- resolved$items
  att <- .crd_zot_attachments(con, items$item_id, c(.crd_zot_pdf, .crd_zot_docx), zotero_dir)
  att$citation_key <- items$citation_key[match(att$item_id, items$item_id)]

  # Zotero's order, skipping a file that is not on disk
  on_disk <- att[att$exists, , drop = FALSE]
  best <- on_disk[!duplicated(on_disk$item_id), , drop = FALSE]

  others <- att[att$item_id %in% best$item_id & !att$src_path %in% best$src_path, , drop = FALSE]
  if (nrow(others) > 0L) {
    others$label <- ifelse(others$exists, basename(others$src_path),
                           paste0(basename(others$src_path), " (not on disk)"))
    groups <- split(others$label, others$citation_key)
    lines <- vapply(names(groups), function(k) {
      paste0("  ", k, ": took ", basename(best$src_path[best$citation_key == k]),
             "; left out ", paste(groups[[k]], collapse = ", "))
    }, character(1L))
    message("Several attachments on one item; took Zotero's own choice ",
            "(PDF; URL the item's own, then any URL, then none; oldest) of the files on disk:\n",
            paste(lines, collapse = "\n"))
  }

  missing <- setdiff(unique(att$citation_key), best$citation_key)
  if (length(missing) > 0L) {
    warning("Attachment file not found on disk for: ", paste(missing, collapse = ", "),
            call. = FALSE)
  }
  not_found <- setdiff(keys, c(best$citation_key, missing, resolved$unresolved))
  if (length(not_found) > 0L) {
    warning("No attachment found in Zotero for: ", paste(not_found, collapse = ", "),
            call. = FALSE)
  }

  if (nrow(best) == 0L) return(empty)
  best <- best[order(best$citation_key), , drop = FALSE]
  tibble::tibble(
    citation_key = best$citation_key,
    src_path     = best$src_path,
    src_type     = ifelse(best$content_type == .crd_zot_pdf, "pdf", "docx")
  )
}

#' Retrieve Zotero abstracts for a vector of citation keys
#'
#' Queries the local Zotero SQLite database for the `abstractNote` field of
#' each supplied citation key. Returns a tibble with one row per key —
#' including keys with no abstract (`abstract = NA`).
#'
#' Keys resolve as in [crd_zot_src_lookup()]: within `library`, never to a
#' trashed item, and a key matching more than one item is `NA` with a warning
#' saying so.
#'
#' @inheritParams crd_zot_src_lookup
#' @param citation_keys `character` vector of BBT citation keys.
#'   `NA` values are silently dropped.
#' @return A [tibble][tibble::tibble] with columns:
#'   - `citation_key` (`character`) — the input key.
#'   - `abstract` (`character`) — abstract text, `NA` if not in database.
#'
#'   Attribute `unresolved`: the keys left `NA` because they matched more than
#'   one item or only another library, as distinct from keys with no abstract.
#' @export
#' @examples
#' toy <- system.file("extdata", package = "cred")
#' crd_zot_abstract_lookup("doe2021NoFile", zotero_dir = toy, library = "user")
crd_zot_abstract_lookup <- function(citation_keys, zotero_dir = "~/Zotero",
                                    library = getOption("cred.zotero_library")) {
  chk::chk_character(citation_keys)
  chk::chk_string(zotero_dir)

  con <- .crd_zot_connect(zotero_dir)
  on.exit(.crd_zot_disconnect(con), add = TRUE)
  lib_id <- .crd_zot_library(con, library)

  keys <- sort(unique(citation_keys[!is.na(citation_keys)]))
  result <- tibble::tibble(citation_key = keys, abstract = rep(NA_character_, length(keys)))
  if (length(keys) == 0L) return(result)

  resolved <- .crd_zot_resolve_keys(con, keys, lib_id)
  items <- resolved$items
  if (nrow(items) > 0L) {
    raw <- RSQLite::dbGetQuery(con, sprintf("
      SELECT id.itemID AS item_id, idv.value AS abstract
      FROM itemData id
      JOIN itemDataValues idv ON idv.valueID = id.valueID
      JOIN fields         f   ON f.fieldID  = id.fieldID
      WHERE f.fieldName = 'abstractNote'
      AND   id.itemID IN (%s)
    ", paste(rep("?", nrow(items)), collapse = ", ")), params = as.list(items$item_id))
    abstract <- as.character(raw$abstract[match(items$item_id, raw$item_id)])
    result$abstract <- abstract[match(result$citation_key, items$citation_key)]
  }

  no_abstract <- setdiff(result$citation_key[is.na(result$abstract)], resolved$unresolved)
  if (length(no_abstract) > 0L) {
    rlang::warn(paste0("No abstract found in Zotero for: ", paste(no_abstract, collapse = ", ")),
                class = "cred_zot_no_abstract")
  }

  attr(result, "unresolved") <- resolved$unresolved
  result
}

#' Map Zotero attachment paths back to citation keys
#'
#' The inverse of [crd_zot_src_lookup()]. A ragnar store records each chunk's
#' `origin` as the absolute path the PDF had on the machine that built it —
#' provenance, but not something you can cite. The durable identifier inside
#' that path is the Zotero attachment key (the parent directory name), which
#' resolves back to a Better BibTeX citation key.
#'
#' @param paths `character` vector of attachment paths of the form
#'   `.../storage/{attachment_key}/{filename}`.
#' @param zotero_dir `character(1)` path to the Zotero data directory.
#'   Default `"~/Zotero"`.
#' @return `character` vector of citation keys, parallel to `paths`, with `NA`
#'   where the path carries no resolvable attachment key.
#' @noRd
.crd_zot_key_from_path <- function(paths, zotero_dir = "~/Zotero") {
  out <- rep(NA_character_, length(paths))
  att_keys <- basename(dirname(paths))
  # Zotero attachment keys are 8 uppercase alphanumeric characters
  valid <- !is.na(att_keys) & grepl("^[A-Z0-9]{8}$", att_keys)
  if (!any(valid)) return(out)

  db_path <- file.path(path.expand(zotero_dir), "zotero.sqlite")
  if (!file.exists(db_path)) return(out)

  keys <- unique(att_keys[valid])
  # A search should not fail because Zotero is writing: the last checkpoint
  # names every key but those added since, and the warning says so.
  con <- tryCatch(.crd_zot_connect(zotero_dir), cred_zot_snapshot_unstable = function(e) {
    rlang::warn(paste0("Zotero was writing to its database throughout the copy, so citation ",
                       "keys are read from its last checkpoint; a key added since then reads NA."),
                class = "cred_zot_snapshot_fallback")
    RSQLite::dbConnect(RSQLite::SQLite(), paste0("file:", db_path, "?mode=ro&immutable=1"))
  })
  on.exit(.crd_zot_disconnect(con), add = TRUE)

  sql <- sprintf("
    SELECT att.key   AS attachment_key,
           idv.value AS citation_key
    FROM items att
    JOIN itemAttachments ia  ON ia.itemID   = att.itemID
    JOIN items           i   ON i.itemID    = ia.parentItemID
    JOIN itemData        id  ON id.itemID   = i.itemID
    JOIN itemDataValues  idv ON id.valueID  = idv.valueID
    JOIN fields          f   ON id.fieldID  = f.fieldID
    WHERE f.fieldName = 'citationKey'
    AND   att.key IN (%s)
  ", paste(rep("?", length(keys)), collapse = ", "))

  raw <- RSQLite::dbGetQuery(con, sql, params = as.list(keys))
  if (nrow(raw) == 0L) return(out)

  out[valid] <- raw$citation_key[match(att_keys[valid], raw$attachment_key)]
  out
}
