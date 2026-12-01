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

# --- the claim view, batch actions, claim filter (#63) -----------------------

test_that(".review_claims gives one row per claim, in document order", {
  d <- review_rows()
  d$verified <- c("auto", "no_match", "auto", "auto", "auto")
  cl <- cred:::.review_claims(d, d)
  expect_equal(cl$claim_group, c(7L, 3L, 9L))
  expect_equal(cl$n, c(2L, 2L, 1L))
  expect_equal(cl$flag, c("all_matched", "mixed", NA))
  expect_equal(cl$claim, c("claim A", "claim B", "claim C"))
})

test_that(".review_claims lists a claim when any of its rows passes the filter", {
  d <- review_rows()
  d$verified <- c("auto", "no_match", "auto", "auto", "auto")
  # row 2 (claim 3) filtered out, row 5 (claim 3) kept: claim 3 still listed,
  # and counted by the full audit
  cl <- cred:::.review_claims(d[c(1L, 5L), ], d)
  expect_equal(cl$claim_group, c(7L, 3L))
  expect_equal(cl$n, c(2L, 2L))
  expect_equal(cl$flag, c("all_matched", "mixed"))
  expect_equal(nrow(cred:::.review_claims(d[0L, ], d)), 0L)
})

set_filters <- function(session, ...) {
  session$setInputs(f_status = "all", f_key = "all", f_section = "all",
                    f_group = "all", hide_done = FALSE, f_paraphrase = "",
                    f_quote = "", view = "row")
  session$setInputs(...)
}

test_that("the claim filter shows one claim alone in both views", {
  skip_if_not_installed("shiny")
  f <- review_server_csv()
  on.exit(unlink(f))
  shiny::testServer(cred:::.crd_aud_review_server(f), {
    set_filters(session, f_group = "3")
    expect_equal(filtered()$row_id, c(2L, 5L))
    session$setInputs(view = "claim")
    expect_equal(claims()$claim_group, 3L)
  })
})

test_that("Mark all sets every row of the claim, a row the filter hides included", {
  skip_if_not_installed("shiny")
  f <- review_server_csv()
  on.exit(unlink(f))
  d <- review_rows()
  d$verified[3] <- "no_match"
  readr::write_csv(d, f, na = "")
  shiny::testServer(cred:::.crd_aud_review_server(f), {
    set_filters(session, f_status = "auto", view = "claim")
    expect_equal(claims()$claim_group, c(7L, 3L, 9L))
    session$setInputs(claims_tbl_rows_selected = 1L)
    expect_equal(claim_rows()$row_id, c(1L, 3L))
    html <- as.character(output$claim_detail$html)
    expect_match(html, "Claim 7, 2 citations")
    expect_match(html, "c2020xxxxx")       # the no_match card, hidden by the filter
    session$setInputs(mark_all_status = "yes", mark_all = 1)
    expect_equal(dat()$verified[dat()$row_id %in% c(1L, 3L)], c("yes", "yes"))
    expect_equal(dat()$verified[dat()$row_id == 2L], "auto")
    expect_true(unsaved())
  })
})

test_that("Update claim applies each card's own verdict and notes", {
  skip_if_not_installed("shiny")
  f <- review_server_csv()
  on.exit(unlink(f))
  shiny::testServer(cred:::.crd_aud_review_server(f), {
    set_filters(session, view = "claim")
    session$setInputs(claims_tbl_rows_selected = 1L)
    invisible(output$claim_detail)
    session$setInputs(card_verified_1 = "auto", card_notes_1 = "",
                      card_verified_3 = "no", card_notes_3 = "wrong source")
    session$setInputs(update_claim = 1)
    expect_equal(dat()$verified[dat()$row_id == 1L], "auto")
    expect_true(is.na(dat()$notes[dat()$row_id == 1L]))
    expect_equal(dat()$verified[dat()$row_id == 3L], "no")
    expect_equal(dat()$notes[dat()$row_id == 3L], "wrong source")
    expect_true(unsaved())
  })
})

test_that("Save refreshes a stored group_flag", {
  skip_if_not_installed("shiny")
  f <- review_server_csv()
  on.exit(unlink(f))
  d <- review_rows()
  d$group_flag <- c("all_matched", "all_matched", "all_matched", NA, "all_matched")
  readr::write_csv(d, f, na = "")
  shiny::testServer(cred:::.crd_aud_review_server(f), {
    set_filters(session, view = "claim")
    session$setInputs(claims_tbl_rows_selected = 2L)   # claim 3: rows 2 and 5
    session$setInputs(mark_all_status = "no", mark_all = 1)
    session$setInputs(save_btn = 1)
    out <- readr::read_csv(f, show_col_types = FALSE)
    expect_equal(out$group_flag[out$row_id %in% c(2L, 5L)], rep("none_matched", 2))
    expect_equal(out$group_flag[out$row_id %in% c(1L, 3L)], rep("all_matched", 2))
  })
})

test_that("Save does not add a group_flag the CSV did not have", {
  skip_if_not_installed("shiny")
  f <- review_server_csv()
  on.exit(unlink(f))
  shiny::testServer(cred:::.crd_aud_review_server(f), {
    set_filters(session, view = "claim")
    session$setInputs(claims_tbl_rows_selected = 1L)
    session$setInputs(mark_all_status = "yes", mark_all = 1)
    session$setInputs(save_btn = 1)
    expect_false("group_flag" %in% names(readr::read_csv(f, show_col_types = FALSE)))
  })
})

test_that("the cards stay on their claim when Mark all moves it out of the filter", {
  skip_if_not_installed("shiny")
  f <- review_server_csv()
  on.exit(unlink(f))
  shiny::testServer(cred:::.crd_aud_review_server(f), {
    set_filters(session, f_status = "auto", view = "claim")
    session$setInputs(claims_tbl_rows_selected = 2L)          # claim 3
    session$setInputs(mark_all_status = "yes", mark_all = 1)
    # claim 3 is no longer "auto", so it left the list; its cards stay
    expect_equal(claims()$claim_group, c(7L, 9L))
    expect_equal(claim_rows()$row_id, c(2L, 5L))
    expect_match(as.character(output$claim_detail$html), "Claim 3, 2 citations")
    # and the next action still reaches claim 3, not what sits at index 2 now
    session$setInputs(mark_all_status = "no", mark_all = 2)
    expect_equal(dat()$verified[dat()$row_id %in% c(2L, 5L)], c("no", "no"))
    expect_equal(dat()$verified[dat()$row_id == 4L], "auto")
  })
})

test_that("the claim view on an audit with no claim_group says what to run", {
  skip_if_not_installed("shiny")
  f <- review_server_csv()
  on.exit(unlink(f))
  d <- review_rows()
  d$claim_group <- NULL
  readr::write_csv(d, f, na = "")
  shiny::testServer(cred:::.crd_aud_review_server(f), {
    set_filters(session, view = "claim")
    expect_equal(nrow(claims()), 0L)
    expect_match(as.character(output$claim_detail$html), "crd_aud_upd")
  })
})

# --- reload and re-apply unsaved edits (#64) ---------------------------------

edit_log <- function(row, col, base, new, base_quote = "a passage") {
  d <- review_rows()
  data.frame(section = d$section[row], citation_key = d$citation_key[row],
             paraphrase = d$paraphrase[row], col = col, base = base, new = new,
             base_quote = base_quote)
}

test_that(".review_reapply puts a human verdict over a machine run's verdict", {
  disk <- review_rows()
  disk$verified[1] <- "no_match"                 # a verify_all run since load
  res <- cred:::.review_reapply(disk, edit_log(1L, "verified", "auto", "yes"))
  expect_equal(res$data$verified[1], "yes")
  expect_equal(nrow(res$skipped), 0L)
  # the log now starts from what the edit was applied over
  expect_equal(res$applied$base, "no_match")
})

test_that(".review_reapply leaves a machine verdict alone when the edit is not a human one", {
  disk <- review_rows()
  disk$verified[1] <- "abstract_match"
  res <- cred:::.review_reapply(disk, edit_log(1L, "verified", "auto", "no_match"))
  expect_equal(res$data$verified[1], "abstract_match")
  expect_match(res$skipped$reason, "changed on disk")
})

test_that(".review_reapply finds a row by its key after row_id is renumbered", {
  disk <- review_rows()
  disk <- rbind(disk[1L, ], disk)               # a new sentence inserted first
  disk$citation_key[1] <- "z2020xxxxx"
  disk$paraphrase[1] <- "a new claim"
  disk$row_id <- seq_len(nrow(disk))
  res <- cred:::.review_reapply(disk, edit_log(3L, "verified", "auto", "no"))
  expect_equal(res$data$verified[res$data$citation_key == "c2020xxxxx"], "no")
  expect_equal(sum(res$data$verified == "no"), 1L)
})

test_that(".review_reapply names an edit whose row is gone, or held twice", {
  disk <- review_rows()[-1L, ]
  res <- cred:::.review_reapply(disk, edit_log(1L, "verified", "auto", "yes"))
  expect_equal(nrow(res$applied), 0L)
  expect_match(res$skipped$reason, "no longer in the audit")

  disk <- review_rows()
  disk <- rbind(disk, disk[1L, ])
  res <- cred:::.review_reapply(disk, edit_log(1L, "verified", "auto", "yes"))
  expect_false(any(res$data$verified == "yes"))
  expect_match(res$skipped$reason, "more than one row")
})

test_that(".review_reapply keeps another review on disk and names it", {
  disk <- review_rows()
  disk$verified[1] <- "no"
  disk$notes[2] <- "theirs"
  edits <- rbind(edit_log(1L, "verified", "auto", "yes"),
                 edit_log(2L, "notes", NA, "mine"))
  res <- cred:::.review_reapply(disk, edits)
  expect_equal(res$data$verified[1], "no")
  expect_equal(res$data$notes[2], "theirs")
  expect_equal(nrow(res$skipped), 2L)
})

test_that(".review_reapply does not put a verdict on a passage the reviewer never read", {
  disk <- review_rows()
  disk$quote[1] <- "a different passage"        # refilled, still auto
  res <- cred:::.review_reapply(disk, edit_log(1L, "verified", "auto", "yes"))
  expect_equal(res$data$verified[1], "auto")
  expect_match(res$skipped$reason, "quote changed")
})

test_that(".review_reapply passes over an edit disk already holds", {
  disk <- review_rows()
  disk$verified[1] <- "yes"
  res <- cred:::.review_reapply(disk, edit_log(1L, "verified", "auto", "yes"))
  expect_equal(nrow(res$skipped), 0L)
  expect_equal(nrow(res$applied), 0L)
})

test_that("the edit log holds only cells that changed, and forgets one set back", {
  skip_if_not_installed("shiny")
  f <- review_server_csv()
  on.exit(unlink(f))
  shiny::testServer(cred:::.crd_aud_review_server(f), {
    set_filters(session, view = "claim")
    session$setInputs(claims_tbl_rows_selected = 1L)   # claim 7: rows 1 and 3
    session$setInputs(card_verified_1 = "auto", card_notes_1 = "",
                      card_verified_3 = "auto", card_notes_3 = "")
    session$setInputs(update_claim = 1)
    expect_equal(nrow(edits()), 0L)
    session$setInputs(card_verified_3 = "no")
    session$setInputs(update_claim = 2)
    expect_equal(nrow(edits()), 1L)
    expect_equal(edits()$citation_key, "c2020xxxxx")
    session$setInputs(card_verified_3 = "auto")
    session$setInputs(update_claim = 3)
    expect_equal(nrow(edits()), 0L)
  })
})

test_that("Reload and re-apply keeps another session's run and the reviewer's edits", {
  skip_if_not_installed("shiny")
  f <- review_server_csv()
  on.exit(unlink(f))
  shiny::testServer(cred:::.crd_aud_review_server(f), {
    set_filters(session)
    session$setInputs(tbl_rows_selected = 1L)
    session$setInputs(edit_verified = "yes", edit_notes = "checked")
    session$setInputs(update_row = 1)
    d <- review_rows()
    d$verified[c(1L, 2L)] <- "no_match"
    external_write(f, d)
    session$elapse(1500)

    session$setInputs(reload_btn = 1)
    expect_equal(pending(), "reload")
    session$setInputs(reload_reapply = 1)
    expect_equal(dat()$verified[dat()$row_id == 1L], "yes")
    expect_equal(dat()$notes[dat()$row_id == 1L], "checked")
    expect_equal(dat()$verified[dat()$row_id == 2L], "no_match")
    expect_true(unsaved())
    expect_false(disk_changed())

    session$setInputs(save_btn = 1)
    out <- readr::read_csv(f, show_col_types = FALSE)
    expect_equal(out$verified[out$row_id %in% 1:2], c("yes", "no_match"))
    expect_equal(nrow(edits()), 0L)
  })
})

test_that("Save onto a changed CSV offers Reload and re-apply", {
  skip_if_not_installed("shiny")
  f <- review_server_csv()
  on.exit(unlink(f))
  shiny::testServer(cred:::.crd_aud_review_server(f), {
    set_filters(session)
    session$setInputs(tbl_rows_selected = 1L)
    session$setInputs(edit_verified = "yes", edit_notes = "")
    session$setInputs(update_row = 1)
    d <- review_rows()[-1L, ]                   # the edited sentence is gone
    d$verified[1] <- "no_match"
    external_write(f, d)
    session$elapse(1500)

    session$setInputs(save_btn = 1)
    expect_equal(pending(), "save")
    session$setInputs(reload_reapply = 1)
    expect_equal(nrow(dat()), 4L)
    expect_equal(dat()$verified[dat()$row_id == 2L], "no_match")
    expect_equal(nrow(skipped()), 1L)
    expect_equal(nrow(edits()), 0L)
  })
})

test_that("Mark all keeps a note typed on a card and not yet applied", {
  skip_if_not_installed("shiny")
  f <- review_server_csv()
  on.exit(unlink(f))
  shiny::testServer(cred:::.crd_aud_review_server(f), {
    set_filters(session, view = "claim")
    session$setInputs(claims_tbl_rows_selected = 1L)   # claim 7: rows 1 and 3
    session$setInputs(card_verified_1 = "auto", card_notes_1 = "",
                      card_verified_3 = "auto", card_notes_3 = "typed, not applied")
    session$setInputs(mark_all_status = "yes", mark_all = 1)
    expect_equal(dat()$notes[dat()$row_id == 3L], "typed, not applied")
    expect_equal(dat()$verified[dat()$row_id %in% c(1L, 3L)], c("yes", "yes"))
  })
})

test_that(".review_keep_choice keeps a selection only while it is a choice", {
  expect_equal(cred:::.review_keep_choice("7", c("all", "3", "7")), "7")
  expect_equal(cred:::.review_keep_choice("8", c("all", "3", "7")), "all")
  expect_equal(cred:::.review_keep_choice("", c("all", "3")), "all")
  expect_equal(cred:::.review_keep_choice(NULL, c("all", "3")), "all")
})

test_that("a blank filter shows every row, never NA rows", {
  skip_if_not_installed("shiny")
  f <- review_server_csv()
  on.exit(unlink(f))
  shiny::testServer(cred:::.crd_aud_review_server(f), {
    set_filters(session, f_group = "", f_key = "", f_section = "")
    expect_equal(sort(filtered()$row_id), 1:5)
    expect_false(anyNA(filtered()$row_id))
  })
})

test_that(".review_live_flag reads the verdicts now, with or without claim_group", {
  d <- review_rows()
  d$verified <- c("yes", "no", "yes", "auto", "no")
  d$group_flag <- "mixed"                       # stale
  expect_equal(cred:::.review_live_flag(d[c(3L, 2L), ], d), c("all_matched", "none_matched"))
  d$claim_group <- NULL                         # counted by section and paraphrase
  expect_equal(cred:::.review_live_flag(d, d),
               c("all_matched", "none_matched", "all_matched", NA, "none_matched"))
})

test_that("a verdict outside the list stays the dropdown's value", {
  ch <- cred:::.review_verdict_choices("Yes")
  expect_equal(unname(ch[1]), "Yes")
  expect_true(all(cred:::.review_verified_choices %in% ch))
  expect_equal(cred:::.review_verdict_choices("auto"), cred:::.review_verified_choices)
  expect_equal(cred:::.review_verdict_choices(NA), cred:::.review_verified_choices)
})

test_that("a card shows a hand-edited verdict as selected", {
  skip_if_not_installed("shiny")
  f <- review_server_csv()
  on.exit(unlink(f))
  d <- review_rows()
  d$verified[3] <- "Yes"
  readr::write_csv(d, f, na = "")
  shiny::testServer(cred:::.crd_aud_review_server(f), {
    set_filters(session, view = "claim")
    session$setInputs(claims_tbl_rows_selected = 1L)
    expect_match(as.character(output$claim_detail$html), '<option value="Yes" selected>')
  })
})

test_that("a cleared Mark all box changes nothing", {
  skip_if_not_installed("shiny")
  f <- review_server_csv()
  on.exit(unlink(f))
  shiny::testServer(cred:::.crd_aud_review_server(f), {
    set_filters(session, view = "claim")
    session$setInputs(claims_tbl_rows_selected = 1L)
    session$setInputs(mark_all_status = "", mark_all = 1)
    expect_equal(dat()$verified, review_rows()$verified)
    expect_false(unsaved())
  })
})
