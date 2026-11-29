# test-zotero.R — resolving citation keys and collections in one library (cred#40)

src_file <- function(res, key) basename(res$src_path[res$citation_key == key])

# ---------------------------------------------------------------------------
# crd_zot_src_lookup(): the three defects in the issue
# ---------------------------------------------------------------------------

test_that("a key in two libraries resolves to the library asked for", {
  dir <- zot_fixture()
  res <- crd_zot_src_lookup("hagen2019Trend", zotero_dir = dir, library = "Central")
  expect_identical(src_file(res, "hagen2019Trend"), "hagen_central.pdf")

  res <- crd_zot_src_lookup("hagen2019Trend", zotero_dir = dir, library = "user")
  expect_identical(src_file(res, "hagen2019Trend"), "hagen_personal.pdf")
})

test_that("with no library, a key in two libraries is left unresolved and named", {
  dir <- zot_fixture()
  withr::local_options(cred.zotero_library = NULL)
  expect_warning(
    res <- crd_zot_src_lookup(c("hagen2019Trend", "martins2022Spatial"), zotero_dir = dir),
    "hagen2019Trend: in more than one library \\(.*\\); pass `library`"
  )
  expect_false("hagen2019Trend" %in% res$citation_key)
  expect_true("martins2022Spatial" %in% res$citation_key)
})

test_that("the cred.zotero_library option supplies the default library", {
  dir <- zot_fixture()
  withr::local_options(cred.zotero_library = "Central")
  res <- crd_zot_src_lookup("hagen2019Trend", zotero_dir = dir)
  expect_identical(src_file(res, "hagen2019Trend"), "hagen_central.pdf")
})

test_that("a trashed attachment is never taken, however new", {
  dir <- zot_fixture()
  res <- crd_zot_src_lookup("martins2022Spatial", zotero_dir = dir, library = "Central")
  expect_identical(src_file(res, "martins2022Spatial"), "martins_live.pdf")
})

test_that("a trashed parent does not resolve", {
  dir <- zot_fixture()
  expect_warning(
    res <- crd_zot_src_lookup("gone2020Trashed", zotero_dir = dir, library = "Central"),
    "gone2020Trashed"
  )
  expect_identical(nrow(res), 0L)
})

test_that("of several PDFs, Zotero's best attachment is taken and the rest are named", {
  dir <- zot_fixture()
  expect_message(
    res <- crd_zot_src_lookup("bottoms2023Critical", zotero_dir = dir, library = "Central"),
    "bottoms2023Critical.*bottoms_report\\.pdf.*bottoms_appendix1\\.pdf"
  )
  expect_identical(src_file(res, "bottoms2023Critical"), "bottoms_report.pdf")
})

test_that("with no URL match, the oldest PDF is taken", {
  dir <- zot_fixture()
  res <- suppressMessages(
    crd_zot_src_lookup("dup2018Copies", zotero_dir = dir, library = "Central")
  )
  expect_identical(src_file(res, "dup2018Copies"), "dup_a.pdf")
})

test_that("an attachment whose URL is the item's own beats an older one", {
  dir <- zot_fixture()
  res <- suppressMessages(
    crd_zot_src_lookup("url2020Match", zotero_dir = dir, library = "Central")
  )
  expect_identical(src_file(res, "url2020Match"), "url_main.pdf")
})

test_that("with no item URL, an attachment that has a URL beats an older one, as in Zotero", {
  dir <- zot_fixture()
  # The reason clause is asserted too, not only the interpolated file names.
  expect_message(
    res <- crd_zot_src_lookup("nourl2019Parent", zotero_dir = dir, library = "Central"),
    "then any URL, then none.*nourl2019Parent: took nourl_withurl\\.pdf; left out nourl_older\\.pdf"
  )
  expect_identical(src_file(res, "nourl2019Parent"), "nourl_withurl.pdf")
})

test_that("\"user\" is My Library alone, not every library without a group", {
  dir <- zot_fixture()
  # Library 9 is a feed: no groups row. Taking every group-less library as
  # "user" recycled the comparison and resolved R-base without a warning.
  expect_warning(
    res <- crd_zot_src_lookup(c("hagen2019Trend", "R-base"), zotero_dir = dir, library = "user"),
    "R-base.*2 items"
  )
  expect_identical(res$citation_key, "hagen2019Trend")
  res <- .crd_zot_collection_pdfs("species", zotero_dir = dir, library = "user")
  expect_identical(basename(res$sources$src_path), "hagen_personal.pdf")
})

test_that("empty results keep their column types", {
  dir <- zot_fixture()
  res <- suppressWarnings(crd_zot_src_lookup("nosuch2000Key", zotero_dir = dir, library = "Central"))
  expect_identical(vapply(res, class, ""), c(citation_key = "character", src_path = "character",
                                             src_type = "character"))
  res <- suppressWarnings(crd_zot_abstract_lookup(c("martins2022Spatial", "nosuch2000Key"),
                                                  zotero_dir = dir, library = "Central"))
  expect_type(res$abstract, "character")
  expect_type(res$citation_key, "character")
})

test_that("attachments added in the same second are picked by lowest itemID", {
  dir <- zot_fixture()
  res <- suppressMessages(
    crd_zot_src_lookup("tie2021Same", zotero_dir = dir, library = "Central")
  )
  expect_identical(src_file(res, "tie2021Same"), "tie_first.pdf")
})

test_that("when the best file is not on disk, the next is taken and the other named", {
  dir <- zot_fixture()
  unlink(zot_att_path(dir, 131, "bottoms_report.pdf"))
  expect_message(
    res <- crd_zot_src_lookup("bottoms2023Critical", zotero_dir = dir, library = "Central"),
    "took bottoms_appendix1\\.pdf; left out bottoms_report\\.pdf \\(not on disk\\)"
  )
  expect_identical(src_file(res, "bottoms2023Critical"), "bottoms_appendix1.pdf")
})

test_that("two live parents sharing a key in one library are left unresolved", {
  dir <- zot_fixture()
  expect_warning(
    res <- crd_zot_src_lookup("R-base", zotero_dir = dir, library = "user"),
    "R-base: on 2 items in My Library; give one of them a different citation key in Zotero"
  )
  expect_identical(nrow(res), 0L)
})

test_that("a linked URL is not a source file", {
  dir <- zot_fixture()
  expect_warning(
    res <- crd_zot_src_lookup("web2021Link", zotero_dir = dir, library = "Central"),
    "web2021Link"
  )
  expect_identical(nrow(res), 0L)
})

test_that("the returned columns are unchanged", {
  dir <- zot_fixture()
  res <- crd_zot_src_lookup("martins2022Spatial", zotero_dir = dir, library = "Central")
  expect_named(res, c("citation_key", "src_path", "src_type"))
  expect_identical(res$src_type, "pdf")
})

# ---------------------------------------------------------------------------
# Naming a library
# ---------------------------------------------------------------------------

test_that("a numeric library is a groupID, never Zotero's machine-local libraryID", {
  dir <- zot_fixture()
  # Satellite's groupID is 5, which is also Central's libraryID. Satellite holds
  # no hagen, so resolving 5 as a libraryID would find Central's copy.
  expect_warning(
    res <- crd_zot_src_lookup("hagen2019Trend", zotero_dir = dir, library = 5),
    "hagen2019Trend"
  )
  expect_identical(nrow(res), 0L)

  res <- crd_zot_src_lookup("hagen2019Trend", zotero_dir = dir, library = 4733734)
  expect_identical(src_file(res, "hagen2019Trend"), "hagen_central.pdf")
})

test_that("an unknown library errors and lists the libraries there are", {
  dir <- zot_fixture()
  expect_error(
    crd_zot_src_lookup("hagen2019Trend", zotero_dir = dir, library = "Nope"),
    "Nope.*\"user\".*Central \\(4733734\\).*Satellite \\(5\\)"
  )
  expect_error(
    crd_zot_src_lookup("hagen2019Trend", zotero_dir = dir, library = 999),
    "999"
  )
  expect_error(
    crd_zot_src_lookup("hagen2019Trend", zotero_dir = dir, library = c("Central", "user"))
  )
})

# ---------------------------------------------------------------------------
# crd_zot_abstract_lookup()
# ---------------------------------------------------------------------------

test_that("abstract lookup returns one row per key, from the library asked for", {
  dir <- zot_fixture()
  res <- crd_zot_abstract_lookup("hagen2019Trend", zotero_dir = dir, library = "Central")
  expect_identical(nrow(res), 1L)
  expect_identical(res$abstract, "Central copy abstract.")
})

test_that("with no library, an abstract for a key in two libraries is NA, not two rows", {
  dir <- zot_fixture()
  withr::local_options(cred.zotero_library = NULL)
  res <- suppressWarnings(crd_zot_abstract_lookup("hagen2019Trend", zotero_dir = dir))
  expect_identical(nrow(res), 1L)
  expect_identical(res$abstract, NA_character_)
})

# ---------------------------------------------------------------------------
# Collections, for crd_store_build()
# ---------------------------------------------------------------------------

test_that("a collection name in two libraries errors with no library given", {
  dir <- zot_fixture()
  withr::local_options(cred.zotero_library = NULL)
  expect_error(
    .crd_zot_collection_pdfs("species", zotero_dir = dir),
    "species.*more than one library.*Central.*My Library|species.*more than one library.*My Library.*Central"
  )
})

test_that("a collection ingests every live PDF of its members, once per file content", {
  dir <- zot_fixture()
  res <- .crd_zot_collection_pdfs("species", zotero_dir = dir, library = "Central")
  got <- res$sources
  expect_setequal(
    basename(got$src_path),
    c("hagen_central.pdf", "martins_live.pdf", "bottoms_report.pdf",
      "bottoms_appendix1.pdf", "dup_a.pdf")
  )
  expect_identical(sum(got$citation_key == "bottoms2023Critical"), 2L)
})

test_that("a collection reports every member it leaves out, and why", {
  dir <- zot_fixture()
  res <- .crd_zot_collection_pdfs("species", zotero_dir = dir, library = "Central")
  out <- res$left_out
  reason <- stats::setNames(out$reason, out$item)
  expect_identical(reason[["ITEM0140"]], "trashed")
  expect_identical(reason[["ITEM0180"]], "no citation key")
  expect_identical(reason[["ITEM0190"]], "no live PDF")
  expect_identical(reason[["ITEM0200"]], "no live PDF")
  expect_identical(reason[["ATT00195"]], "standalone attachment")
  expect_identical(reason[["NOTE0197"]], "note")
  expect_identical(nrow(out), 6L)
})

test_that("a collection with no items of its own says subcollections are not included", {
  dir <- zot_fixture()
  expect_error(
    .crd_zot_collection_pdfs("project", zotero_dir = dir, library = "Central"),
    "no items of its own.*Subcollections"
  )
  res <- .crd_zot_collection_pdfs("project/sub", zotero_dir = dir, library = "Central")
  expect_identical(basename(res$sources$src_path), "martins_live.pdf")
})

test_that("a collection leaves out a member whose key another live item shares", {
  dir <- zot_fixture()
  con <- DBI::dbConnect(RSQLite::SQLite(), file.path(dir, "zotero.sqlite"))
  DBI::dbExecute(con, "INSERT INTO collections VALUES (6, 'rpkgs', NULL, 1, 'COLL0006')")
  DBI::dbExecute(con, "INSERT INTO collectionItems (collectionID, itemID) VALUES (6, 170), (6, 100)")
  DBI::dbDisconnect(con)
  expect_warning(
    res <- .crd_zot_collection_pdfs("rpkgs", zotero_dir = dir, library = "user"),
    "R-base.*2 items",
    class = "cred_zot_ambiguous"
  )
  expect_identical(basename(res$sources$src_path), "hagen_personal.pdf")
  expect_identical(res$left_out$reason, "citation key shared by several items")
})

test_that("a trashed collection is not found", {
  dir <- zot_fixture()
  expect_error(
    .crd_zot_collection_pdfs("old", zotero_dir = dir, library = "Central"),
    "old"
  )
})

test_that("citation keys for a store take every live PDF, once per file content", {
  dir <- zot_fixture()
  res <- .crd_zot_key_pdfs(c("bottoms2023Critical", "dup2018Copies", "martins2022Spatial"),
                           zotero_dir = dir, library = "Central")
  expect_setequal(
    basename(res$sources$src_path),
    c("bottoms_report.pdf", "bottoms_appendix1.pdf", "dup_a.pdf", "martins_live.pdf")
  )
})

test_that("keys for a store report the ones that did not resolve", {
  dir <- zot_fixture()
  res <- suppressWarnings(
    .crd_zot_key_pdfs(c("martins2022Spatial", "nosuch2000Key", "hagen2019Trend"),
                      zotero_dir = dir, library = NULL)
  )
  reason <- stats::setNames(res$left_out$reason, res$left_out$citation_key)
  expect_identical(reason[["nosuch2000Key"]], "not found in Zotero")
  expect_identical(reason[["hagen2019Trend"]], "unresolved (see warning)")
  expect_identical(basename(res$sources$src_path), "martins_live.pdf")
})

test_that("an empty set of keys resolves to nothing, without an SQL error", {
  dir <- zot_fixture()
  withr::local_options(cred.zotero_library = NULL)
  res <- .crd_zot_key_pdfs(character(), zotero_dir = dir, library = "Central")
  expect_identical(nrow(res$sources), 0L)
  expect_identical(nrow(res$left_out), 0L)
  expect_identical(nrow(crd_zot_src_lookup(character(), zotero_dir = dir)), 0L)
})

test_that("a parent/child path picks one of several same-named collections", {
  dir <- zot_fixture()
  # Both "species" collections are top-level, so a path cannot separate them;
  # the library can.
  res <- .crd_zot_collection_pdfs("species", zotero_dir = dir, library = "user")
  expect_identical(basename(res$sources$src_path), "hagen_personal.pdf")
})

test_that("identical bytes under two different items are both kept", {
  dir <- zot_fixture()
  # Give martins the same bytes as hagen. They are two citations, so dropping
  # one as a duplicate would leave its key with no document at all.
  writeLines("hagen_central.pdf", zot_att_path(dir, 121, "martins_live.pdf"))
  res <- .crd_zot_collection_pdfs("species", zotero_dir = dir, library = "Central")
  expect_true(all(c("hagen_central.pdf", "martins_live.pdf") %in% basename(res$sources$src_path)))
})

# ---------------------------------------------------------------------------
# The audit callers
# ---------------------------------------------------------------------------

test_that("verify_abstract lets an ambiguity warning through and does not error", {
  dir <- zot_fixture()
  withr::local_options(cred.zotero_library = NULL)
  audit_file <- withr::local_tempfile(fileext = ".csv")
  readr::write_csv(tibble::tibble(
    section = "s", citation_key = "hagen2019Trend", paraphrase = "copy abstract",
    paraphrase_eval = "copy abstract", quote = NA_character_,
    page_or_section = NA_character_, verified = NA_character_, notes = NA_character_
  ), audit_file, na = "")
  expect_warning(
    expect_message(crd_aud_verify_abstract(audit_file, zotero_dir = dir),
                   "0 keys with no abstract in Zotero, 1 keys unresolved"),
    class = "cred_zot_ambiguous"
  )
})

test_that("a profile option naming a group does not break an explicit library", {
  toy <- system.file("extdata", package = "cred")
  skip_if(toy == "", "toy extdata not found")
  withr::local_options(cred.zotero_library = "NewGraphEnvironment")
  res <- crd_zot_src_lookup("smith2020SalmonHabitat", zotero_dir = toy, library = "user")
  expect_identical(res$citation_key, "smith2020SalmonHabitat")
  expect_error(crd_zot_src_lookup("smith2020SalmonHabitat", zotero_dir = toy),
               "NewGraphEnvironment")
})

# ---------------------------------------------------------------------------
# The shipped toy database keeps up with the schema cred reads
# ---------------------------------------------------------------------------

test_that("the toy database has every table and column the queries read", {
  toy <- system.file("extdata", "zotero.sqlite", package = "cred")
  skip_if(toy == "", "toy extdata not found")
  con <- DBI::dbConnect(RSQLite::SQLite(), paste0("file:", toy, "?mode=ro&immutable=1"))
  on.exit(DBI::dbDisconnect(con), add = TRUE)

  ref <- DBI::dbConnect(RSQLite::SQLite(), ":memory:")
  on.exit(DBI::dbDisconnect(ref), add = TRUE)
  for (ddl in zot_schema) DBI::dbExecute(ref, ddl)

  for (tbl in names(zot_schema)) {
    want <- DBI::dbGetQuery(ref, sprintf("PRAGMA table_info(%s)", tbl))$name
    have <- DBI::dbGetQuery(con, sprintf("PRAGMA table_info(%s)", tbl))$name
    expect_true(all(want %in% have), info = paste(tbl, ":", setdiff(want, have)))
  }
})

# ---------------------------------------------------------------------------
# Zotero 10's WAL mode (#45): commits not yet checkpointed are read
# ---------------------------------------------------------------------------

test_that("the WAL fixture reaches the failure: an immutable read misses the log", {
  dir <- zot_wal(zot_fixture())
  expect_gt(file.size(file.path(dir, "zotero.sqlite-wal")), 0)
  con <- DBI::dbConnect(RSQLite::SQLite(),
                        paste0("file:", file.path(dir, "zotero.sqlite"), "?mode=ro&immutable=1"))
  on.exit(DBI::dbDisconnect(con), add = TRUE)
  expect_identical(DBI::dbGetQuery(con, "SELECT count(*) AS n FROM items WHERE itemID = 300")$n, 0L)
})

test_that("a lookup reads an item whose commit is still in the -wal", {
  dir <- zot_wal(zot_fixture())
  res <- crd_zot_src_lookup("wal2026Synced", zotero_dir = dir, library = "Central")
  expect_identical(src_file(res, "wal2026Synced"), "wal_synced.pdf")
  abs <- crd_zot_abstract_lookup("wal2026Synced", zotero_dir = dir, library = "Central")
  expect_identical(abs$abstract, "Synced abstract.")
})

test_that("a store's sources and a search's citation keys read the -wal too", {
  dir <- zot_wal(zot_fixture())
  src <- .crd_zot_key_pdfs("wal2026Synced", zotero_dir = dir, library = "Central")$sources
  expect_identical(basename(src$src_path), "wal_synced.pdf")
  expect_identical(
    .crd_zot_key_from_path(file.path(dir, "storage", "ATT00301", "wal_synced.pdf"), zotero_dir = dir),
    "wal2026Synced"
  )
})

test_that("a read through a snapshot leaves no copy behind", {
  dir <- zot_wal(zot_fixture())
  before <- zot_snapshots()
  crd_zot_src_lookup("wal2026Synced", zotero_dir = dir, library = "Central")
  .crd_zot_key_from_path(file.path(dir, "storage", "ATT00301", "wal_synced.pdf"), zotero_dir = dir)
  expect_identical(zot_snapshots(), before)
})

test_that("with no -wal, the database itself is opened, immutable, and never copied", {
  dir <- zot_fixture()
  con <- .crd_zot_connect(dir)
  db <- con@dbname
  .crd_zot_disconnect(con)
  expect_match(db, "immutable=1", fixed = TRUE)
  expect_identical(normalizePath(sub("[?].*$", "", sub("^file:", "", db))),
                   normalizePath(file.path(dir, "zotero.sqlite")))
  expect_true(file.exists(file.path(dir, "zotero.sqlite")))
})

test_that("an empty -wal, as a checkpoint leaves it, is read without a copy", {
  dir <- zot_fixture()
  file.create(file.path(dir, "zotero.sqlite-wal"))
  con <- .crd_zot_connect(dir)
  db <- con@dbname
  .crd_zot_disconnect(con)
  expect_false(grepl("cred-zotero-snapshot-", db, fixed = TRUE))
})

test_that("crd_zot_snapshot() returns one self-contained file holding every commit", {
  dir <- zot_wal(zot_fixture())
  snap <- crd_zot_snapshot(dir)
  on.exit(unlink(dirname(snap), recursive = TRUE), add = TRUE)
  expect_identical(list.files(dirname(snap)), "zotero.sqlite")
  # Bytes 18-19 of the header: 01 01 is a rollback journal, 02 02 WAL.
  expect_identical(readBin(snap, "raw", 20L)[19:20], as.raw(c(1, 1)))
  con <- DBI::dbConnect(RSQLite::SQLite(), paste0("file:", snap, "?mode=ro&immutable=1"))
  on.exit(DBI::dbDisconnect(con), add = TRUE)
  expect_identical(DBI::dbGetQuery(con, "SELECT count(*) AS n FROM items WHERE itemID = 300")$n, 1L)
})

test_that("crd_zot_snapshot() refuses a dest that exists, and leaves it alone", {
  dir <- zot_fixture()
  dest <- withr::local_tempdir()
  writeLines("mine", file.path(dest, "keep.txt"))
  expect_error(crd_zot_snapshot(dir, dest = dest), "already exists")
  expect_true(file.exists(file.path(dest, "keep.txt")))
})

test_that("a database that changes during every copy is refused, and nothing is left", {
  dir <- zot_wal(zot_fixture())
  db <- file.path(dir, "zotero.sqlite-wal")
  n <- 0L
  local_mocked_bindings(.crd_zot_copy_files = function(from, to_dir) {
    n <<- n + 1L
    ok <- all(file.copy(from, to_dir, overwrite = TRUE))
    # Zotero writing mid-copy: the log grows.
    cat("more", file = db, append = TRUE)
    ok
  })
  dest <- file.path(withr::local_tempdir(), "snap")
  err <- expect_error(crd_zot_snapshot(dir, dest = dest, tries = 2L),
                      class = "cred_zot_snapshot_unstable")
  expect_match(conditionMessage(err), "each of 2 attempts")
  expect_identical(n, 2L)
  expect_false(file.exists(dest))
})

test_that("a copy that raced a write is taken again, and the retry is kept", {
  dir <- zot_wal(zot_fixture())
  n <- 0L
  local_mocked_bindings(.crd_zot_copy_files = function(from, to_dir) {
    n <<- n + 1L
    ok <- all(file.copy(from, to_dir, overwrite = TRUE))
    if (n == 1L) Sys.setFileTime(from[1L], Sys.time() + 60)
    ok
  })
  snap <- crd_zot_snapshot(dir)
  on.exit(unlink(dirname(snap), recursive = TRUE), add = TRUE)
  expect_identical(n, 2L)
  con <- DBI::dbConnect(RSQLite::SQLite(), snap)
  on.exit(DBI::dbDisconnect(con), add = TRUE)
  expect_identical(DBI::dbGetQuery(con, "SELECT count(*) AS n FROM items WHERE itemID = 300")$n, 1L)
})

# ---------------------------------------------------------------------------
# A store source's item identity (#53)
# ---------------------------------------------------------------------------

test_that("a store source carries its parent's key, library, version and attachment", {
  dir <- zot_fixture()
  src <- .crd_zot_key_pdfs("hagen2019Trend", zotero_dir = dir, library = "Central")$sources
  expect_identical(src$item_key, "ITEM0110")
  expect_identical(src$library, "4733734")
  expect_identical(src$attachment_key, "ATT00111")
  expect_identical(src$item_version, 110L)
  expect_identical(src$item_modified, "2021-01-01 00:00:00")

  src <- .crd_zot_key_pdfs("hagen2019Trend", zotero_dir = dir, library = "user")$sources
  expect_identical(c(src$item_key, src$library), c("ITEM0100", "user"))
})

test_that("a collection's sources carry each member's identity, one per PDF", {
  dir <- zot_fixture()
  src <- .crd_zot_collection_pdfs("species", zotero_dir = dir, library = "Central")$sources
  expect_true(all(src$library == "4733734"))
  expect_identical(unique(src$item_key[src$citation_key == "bottoms2023Critical"]), "ITEM0130")
  expect_identical(sort(src$attachment_key[src$citation_key == "bottoms2023Critical"]),
                   c("ATT00131", "ATT00132"))
})

test_that("a search's citation keys fall back to the last checkpoint while Zotero keeps writing", {
  dir <- zot_wal(zot_fixture())
  local_mocked_bindings(crd_zot_snapshot = function(...) {
    rlang::abort("unstable", class = "cred_zot_snapshot_unstable")
  })
  paths <- c(zot_att_path(dir, 111, "hagen_central.pdf"),
             file.path(dir, "storage", "ATT00301", "wal_synced.pdf"))
  expect_warning(keys <- .crd_zot_key_from_path(paths, zotero_dir = dir),
                 class = "cred_zot_snapshot_fallback")
  # The checkpointed key is named; the one only in the log is not.
  expect_identical(keys, c("hagen2019Trend", NA))
  # A lookup, unlike a search, refuses rather than read a stale library.
  expect_error(crd_zot_src_lookup("wal2026Synced", zotero_dir = dir, library = "Central"),
               class = "cred_zot_snapshot_unstable")
})

test_that("a snapshot the caller took is theirs: reading from it never removes it", {
  dir <- zot_wal(zot_fixture())
  snap <- crd_zot_snapshot(dir)
  on.exit(unlink(dirname(snap), recursive = TRUE), add = TRUE)
  # A snapshot used as a Zotero data directory, twice: the second read needs it still there.
  for (i in 1:2) {
    abs <- crd_zot_abstract_lookup("wal2026Synced", zotero_dir = dirname(snap), library = "Central")
    expect_identical(abs$abstract, "Synced abstract.")
  }
  expect_true(file.exists(snap))
})

test_that("a copy that fails while the files hold still is a copy error, not Zotero writing", {
  dir <- zot_wal(zot_fixture())
  n <- 0L
  local_mocked_bindings(.crd_zot_copy_files = function(from, to_dir) {
    n <<- n + 1L
    warning("No space left on device")
    FALSE
  })
  dest <- file.path(withr::local_tempdir(), "snap")
  err <- expect_error(crd_zot_snapshot(dir, dest = dest), class = "cred_zot_snapshot_copy")
  expect_match(conditionMessage(err), "No space left on device", fixed = TRUE)
  expect_false(inherits(err, "cred_zot_snapshot_unstable"))
  expect_identical(n, 1L)
  expect_false(file.exists(dest))
  # A search does not take a disk fault for Zotero writing: it stops.
  expect_error(
    .crd_zot_key_from_path(file.path(dir, "storage", "ATT00301", "wal_synced.pdf"), zotero_dir = dir),
    class = "cred_zot_snapshot_copy"
  )
})

test_that("a read-only database is copied writable, so its log can be folded in", {
  dir <- zot_wal(zot_fixture())
  db <- file.path(dir, c("zotero.sqlite", "zotero.sqlite-wal"))
  Sys.chmod(db, "0444")
  withr::defer(Sys.chmod(db, "0644"))
  res <- crd_zot_src_lookup("wal2026Synced", zotero_dir = dir, library = "Central")
  expect_identical(src_file(res, "wal2026Synced"), "wal_synced.pdf")
})

test_that("a log that cannot be folded in stops with its own class and cause", {
  dir <- zot_wal(zot_fixture())
  # A copy left read-only: the checkpoint cannot write it.
  local_mocked_bindings(.crd_zot_copy_files = function(from, to_dir) {
    ok <- all(file.copy(from, to_dir, overwrite = TRUE))
    Sys.chmod(file.path(to_dir, basename(from)), "0444")
    ok
  })
  dest <- file.path(withr::local_tempdir(), "snap")
  err <- expect_error(crd_zot_snapshot(dir, dest = dest), class = "cred_zot_snapshot_fold")
  expect_match(conditionMessage(err), "Could not fold")
  expect_false(file.exists(dest))
})
