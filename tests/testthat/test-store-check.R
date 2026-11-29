# Tests for crd_store_check() and the item record a search reads (#53).
#
# A store here is a duckdb file holding only what crd_store_check() reads:
# `documents (origin)` and, when given, `cred_items`. Zotero is the
# multi-library fixture of helper-zotero.R.

local_check_store <- function(origins, items = NULL, env = parent.frame()) {
  skip_if_not_installed("duckdb")
  path <- file.path(withr::local_tempdir(.local_envir = env), "store.duckdb")
  con <- DBI::dbConnect(duckdb::duckdb(), path)
  on.exit(DBI::dbDisconnect(con, shutdown = TRUE), add = TRUE)
  DBI::dbExecute(con, "CREATE TABLE documents (origin VARCHAR)")
  DBI::dbAppendTable(con, "documents", data.frame(origin = origins))
  if (!is.null(items)) .crd_items_write(con, items)
  path
}

rec <- function(origin, item_key, library, version, modified = "2021-01-01 00:00:00",
                attachment = basename(dirname(origin))) {
  data.frame(origin_id = .crd_origin_id(origin), item_key = item_key, library = library,
             attachment_key = attachment, item_version = as.integer(version),
             item_modified = modified)
}

test_that("each document's item is checked against Zotero now", {
  dir <- zot_fixture()
  o <- function(att, file) file.path("/elsewhere/Zotero/storage", att, file)
  docs <- c(ok = o("ATT00111", "hagen_central.pdf"),
            changed_v = o("ATT00121", "martins_live.pdf"),
            changed_m = o("ATT00131", "bottoms_report.pdf"),
            trashed = o("ATT00141", "gone.pdf"),
            missing = o("ATT09999", "nosuch.pdf"),
            nolib = o("ATT00151", "hagen_personal.pdf"),
            att_trashed = o("ATT00129", "martins_trashed.pdf"),
            att_moved = o("ATT00221", "tie_first.pdf"),
            bare = o("ATT00161", "dup_a.pdf"))
  items <- rbind(
    rec(docs[["ok"]], "ITEM0110", "4733734", 110L),
    rec(docs[["changed_v"]], "ITEM0120", "4733734", 1L),
    rec(docs[["changed_m"]], "ITEM0130", "4733734", 130L, modified = "2020-06-01 00:00:00"),
    rec(docs[["trashed"]], "ITEM0140", "4733734", 140L),
    rec(docs[["missing"]], "ITEM9999", "4733734", 1L),
    rec(docs[["nolib"]], "ITEM0100", "424242", 100L),
    # A live item whose attachment was trashed, and one recorded under another item.
    rec(docs[["att_trashed"]], "ITEM0120", "4733734", 120L),
    rec(docs[["att_moved"]], "ITEM0110", "4733734", 110L)
  )
  path <- local_check_store(unname(docs), items)
  chk <- crd_store_check(path, zotero_dir = dir)

  status <- setNames(chk$status, names(docs)[match(chk$origin, docs)])
  expect_identical(status[names(docs)],
                   c(ok = "ok", changed_v = "changed", changed_m = "changed", trashed = "trashed",
                     missing = "missing", nolib = "no_library", att_trashed = "attachment_gone",
                     att_moved = "attachment_gone", bare = "not_recorded"))
  ok <- chk[chk$origin == docs[["ok"]], ]
  expect_identical(ok$citation_key, "hagen2019Trend")
  expect_identical(c(ok$item_version, ok$item_version_now), c(110L, 110L))
  cv <- chk[chk$origin == docs[["changed_v"]], ]
  expect_identical(c(cv$item_version, cv$item_version_now), c(1L, 120L))
  expect_identical(chk$origin, sort(unname(docs), method = "radix"))
})

test_that("a store with no item record reads as not recorded throughout", {
  dir <- zot_fixture()
  path <- local_check_store(c("/a/storage/ATT00111/hagen_central.pdf", "/b/linked.pdf"))
  expect_no_warning(chk <- crd_store_check(path, zotero_dir = dir))
  expect_identical(chk$status, c("not_recorded", "not_recorded"))
  expect_true(all(is.na(chk$item_key)))
})

test_that("a file under two items has a row for each", {
  dir <- zot_fixture()
  f <- "/shared/linked.pdf"
  path <- local_check_store(f, rbind(rec(f, "ITEM0110", "4733734", 110L, attachment = "ATT00111"),
                                     rec(f, "ITEM0130", "4733734", 130L, attachment = "ATT00131")))
  chk <- crd_store_check(path, zotero_dir = dir)
  expect_identical(chk$item_key, c("ITEM0110", "ITEM0130"))
  expect_identical(chk$status, c("ok", "ok"))
})

test_that("crd_store_check() takes a connected store, and refuses anything else", {
  dir <- zot_fixture()
  store <- local_ragnar_store()
  n <- DBI::dbGetQuery(store@con, "SELECT count(*) AS n FROM documents")$n
  expect_no_warning(chk <- crd_store_check(store, zotero_dir = dir))
  expect_identical(nrow(chk), as.integer(n))
  expect_true(all(chk$status == "not_recorded"))
  expect_error(crd_store_check(42, zotero_dir = dir), "must be a path to a store")
  expect_error(crd_store_check(file.path(tempdir(), "nosuch.duckdb"), zotero_dir = dir), "No store at")
})

test_that("a search joins a file's two items with /, and names none it has no record of", {
  skip_if_not_installed("duckdb")
  con <- DBI::dbConnect(duckdb::duckdb())
  on.exit(DBI::dbDisconnect(con, shutdown = TRUE), add = TRUE)
  origins <- c("/x/storage/AAAA1111/a.pdf", "/shared/linked.pdf", "/x/storage/ZZZZ9999/z.pdf")
  expect_identical(.crd_search_items(con, origins),
                   list(item_key = rep(NA_character_, 3L), library = rep(NA_character_, 3L)))
  .crd_items_write(con, rbind(rec(origins[1], "ITEMA", "user", 1L),
                              rec(origins[2], "ITEMB", "4733734", 1L),
                              rec(origins[2], "ITEMC", "4733734", 1L)))
  got <- .crd_search_items(con, origins)
  expect_identical(got$item_key, c("ITEMA", "ITEMB/ITEMC", NA))
  expect_identical(got$library, c("user", "4733734", NA))
})

test_that("the item record refuses a repeated item and a row with no origin", {
  skip_if_not_installed("duckdb")
  con <- DBI::dbConnect(duckdb::duckdb())
  on.exit(DBI::dbDisconnect(con, shutdown = TRUE), add = TRUE)
  r <- rec("/x/storage/AAAA1111/a.pdf", "ITEMA", "user", 1L)
  expect_error(.crd_items_write(con, rbind(r, r)), "holds each document's item once")
  r$origin_id <- NA
  expect_error(.crd_items_write(con, r), "origin on every row")
  expect_error(.crd_items_write(con, data.frame(origin_id = "a")), "needs the columns")
})
