# test-review.R — review app helpers and server (#21, #18)

review_rows <- function() {
  tibble::tibble(
    row_id       = 1:5,
    section      = "intro",
    claim_group  = c(7L, 3L, 7L, 9L, 3L),
    citation_key = c("a2020xxxxx", "b2020xxxxx", "c2020xxxxx", "d2020xxxxx", "e2020xxxxx"),
    paraphrase   = c("claim A", "claim B", "claim A", "claim C", "claim B"),
    quote        = "a passage",
    page_or_section = "1",
    verified     = "auto",
    notes        = NA_character_
  )
}

test_that(".review_sort puts a group's rows together, groups in document order", {
  d <- review_rows()
  expect_equal(cred:::.review_sort(d, d)$row_id, c(1L, 3L, 2L, 5L, 4L))
})

test_that(".review_sort orders a filtered subset by groups of the full audit", {
  d <- review_rows()
  sub <- d[c(5L, 3L, 2L), ]
  expect_equal(cred:::.review_sort(sub, d)$row_id, c(3L, 2L, 5L))
})

test_that(".review_sort falls back to row order without claim_group", {
  d <- review_rows()
  d$claim_group <- NULL
  expect_equal(cred:::.review_sort(d[c(4L, 1L), ], d)$row_id, c(1L, 4L))
})

test_that(".review_group_label names a group of more than one citation", {
  d <- review_rows()
  expect_equal(cred:::.review_group_label(d[1L, ], d), "Group 7, 2 citations")
  expect_null(cred:::.review_group_label(d[4L, ], d))
  d$claim_group <- NULL
  expect_null(cred:::.review_group_label(d[1L, ], d))
})

# --- the server: reload and save guards (#18) --------------------------------

review_server_csv <- function() {
  f <- tempfile(fileext = ".csv")
  readr::write_csv(review_rows(), f, na = "")
  f
}

# Rewrite the CSV as another session would, with an mtime clearly later
external_write <- function(f, d) {
  readr::write_csv(d, f, na = "")
  Sys.setFileTime(f, Sys.time() + 10)
}

test_that("Reload picks up a CSV rewritten on disk", {
  skip_if_not_installed("shiny")
  f <- review_server_csv()
  on.exit(unlink(f))
  shiny::testServer(cred:::.crd_aud_review_server(f), {
    d <- review_rows()
    d$verified[1] <- "no_match"
    external_write(f, d)
    session$elapse(1500)
    expect_true(disk_changed())

    session$setInputs(reload_btn = 1)
    expect_equal(dat()$verified[1], "no_match")
    expect_false(disk_changed())
    expect_null(pending())
  })
})

test_that("Reload with unsaved edits asks first, and Cancel keeps them", {
  skip_if_not_installed("shiny")
  f <- review_server_csv()
  on.exit(unlink(f))
  shiny::testServer(cred:::.crd_aud_review_server(f), {
    session$setInputs(f_status = "all", f_key = "all", f_section = "all",
                      hide_done = FALSE, f_paraphrase = "", f_quote = "")
    session$setInputs(tbl_rows_selected = 1L)
    session$setInputs(edit_verified = "yes", edit_notes = "checked")
    session$setInputs(update_row = 1)
    expect_true(unsaved())

    session$setInputs(reload_btn = 1)
    expect_equal(pending(), "reload")
    expect_equal(dat()$verified[dat()$row_id == 1L], "yes")

    session$setInputs(modal_cancel = 1)
    expect_null(pending())
    expect_equal(dat()$verified[dat()$row_id == 1L], "yes")

    session$setInputs(reload_btn = 2)
    session$setInputs(reload_confirm = 1)
    expect_equal(dat()$verified[dat()$row_id == 1L], "auto")
    expect_false(unsaved())
  })
})

test_that("Save onto a CSV changed on disk asks before overwriting", {
  skip_if_not_installed("shiny")
  f <- review_server_csv()
  on.exit(unlink(f))
  shiny::testServer(cred:::.crd_aud_review_server(f), {
    d <- review_rows()
    d$notes <- "from the other session"
    external_write(f, d)
    session$elapse(1500)

    session$setInputs(save_btn = 1)
    expect_equal(pending(), "save")
    expect_equal(readr::read_csv(f, show_col_types = FALSE)$notes[1],
                 "from the other session")

    session$setInputs(save_confirm = 1)
    expect_null(pending())
    expect_true(all(is.na(readr::read_csv(f, show_col_types = FALSE)$notes)))
    # The app's own write is not a change on disk once the poll has seen it
    session$elapse(1500)
    expect_false(disk_changed())
  })
})

test_that("Save writes at once when the CSV has not changed on disk", {
  skip_if_not_installed("shiny")
  f <- review_server_csv()
  on.exit(unlink(f))
  shiny::testServer(cred:::.crd_aud_review_server(f), {
    session$setInputs(save_btn = 1)
    expect_null(pending())
    expect_false(unsaved())
    expect_false(is.null(last_save()))
  })
})

test_that("the server orders rows by claim group", {
  skip_if_not_installed("shiny")
  f <- review_server_csv()
  on.exit(unlink(f))
  shiny::testServer(cred:::.crd_aud_review_server(f), {
    session$setInputs(f_status = "all", f_key = "all", f_section = "all",
                      hide_done = FALSE, f_paraphrase = "", f_quote = "")
    expect_equal(filtered()$row_id, c(1L, 3L, 2L, 5L, 4L))
  })
})

test_that("Reload of a deleted CSV keeps the rows already loaded", {
  skip_if_not_installed("shiny")
  f <- review_server_csv()
  shiny::testServer(cred:::.crd_aud_review_server(f), {
    unlink(f)
    session$setInputs(reload_btn = 1)
    expect_equal(nrow(dat()), 5L)
  })
})

# --- plan review: the group's sources side by side (#21 Tier 2) --------------

test_that(".review_group_rows lists every row of the claim from the full audit", {
  d <- review_rows()
  d$verified <- c("auto", "no_match", "yes", "auto", NA)
  sib <- cred:::.review_group_rows(d[1L, ], d)
  expect_equal(sib$row_id, c(1L, 3L))
  expect_equal(sib$verified, c("auto", "yes"))
  expect_null(cred:::.review_group_rows(d[4L, ], d))
})

test_that("the detail panel lists the group's sources whatever the status filter", {
  skip_if_not_installed("shiny")
  f <- review_server_csv()
  on.exit(unlink(f))
  d <- review_rows()
  d$verified <- c("auto", "auto", "no_match", "auto", "auto")
  d$abstract_check <- c(NA, NA, "fail", NA, NA)
  readr::write_csv(d, f, na = "")
  shiny::testServer(cred:::.crd_aud_review_server(f), {
    session$setInputs(f_status = "auto", f_key = "all", f_section = "all",
                      hide_done = FALSE, f_paraphrase = "", f_quote = "")
    session$setInputs(tbl_rows_selected = 1L)
    html <- as.character(output$detail$html)
    expect_match(html, "Group 7, 2 citations")
    expect_match(html, "c2020xxxxx")      # the no_match sibling, hidden by the filter
    expect_match(html, "abstract check: fail")
  })
})

test_that("an abstract_match row keeps its status in the edit dropdown", {
  skip_if_not_installed("shiny")
  f <- review_server_csv()
  on.exit(unlink(f))
  d <- review_rows()
  d$verified[1] <- "abstract_match"
  readr::write_csv(d, f, na = "")
  shiny::testServer(cred:::.crd_aud_review_server(f), {
    session$setInputs(f_status = "all", f_key = "all", f_section = "all",
                      hide_done = FALSE, f_paraphrase = "", f_quote = "")
    session$setInputs(tbl_rows_selected = 1L)
    html <- as.character(output$detail$html)
    expect_match(html, '<option value="abstract_match" selected>')
  })
})
