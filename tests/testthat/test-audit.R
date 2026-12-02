test_that("crd_aud_fill_src fills quote and page_or_section for docx source", {
  # Build a minimal audit CSV
  tmp_csv <- tempfile(fileext = ".csv")
  audit <- tibble::tibble(
    section         = "intro",
    citation_key    = "mock2024",
    paraphrase      = "beaver dams reduce summer stream temperatures",
    quote           = NA_character_,
    claim_type      = NA_character_,
    page_or_section = NA_character_,
    verified        = NA_character_,
    notes           = NA_character_
  )
  readr::write_excel_csv(audit, tmp_csv, na = "")

  # Build a minimal docx-like source tibble
  mock_src <- tibble::tibble(
    doc_index    = 1L:3L,
    content_type = "paragraph",
    style_name   = "Normal",
    text         = c(
      "Beaver dams moderate summer stream temperatures by increasing hyporheic exchange.",
      "Road density is a common metric of watershed disturbance.",
      "Salmon return to their natal streams to spawn."
    ),
    level        = NA_integer_
  )

  result <- crd_aud_fill_src(tmp_csv, mock_src, citation_key = "mock2024")

  expect_equal(result$verified[1L], "auto")
  expect_equal(result$page_or_section[1L], "1")
  expect_true(nchar(result$quote[1L]) > 0L)
  unlink(tmp_csv)
})

test_that("crd_aud_fill_src sets no_match when score below threshold", {
  tmp_csv <- tempfile(fileext = ".csv")
  audit <- tibble::tibble(
    section         = "intro",
    citation_key    = "mock2024",
    paraphrase      = "xyzzy frobble snorkel wubble unrelated",
    quote           = NA_character_,
    claim_type      = NA_character_,
    page_or_section = NA_character_,
    verified        = NA_character_,
    notes           = NA_character_
  )
  readr::write_excel_csv(audit, tmp_csv, na = "")

  mock_src <- tibble::tibble(
    doc_index    = 1L,
    content_type = "paragraph",
    style_name   = "Normal",
    text         = "Salmon return to their natal streams to spawn.",
    level        = NA_integer_
  )

  result <- crd_aud_fill_src(tmp_csv, mock_src, citation_key = "mock2024",
                              min_score = 0.9)
  expect_equal(result$verified[1L], "no_match")
  unlink(tmp_csv)
})

test_that("crd_aud_fill_src skips already-verified rows", {
  tmp_csv <- tempfile(fileext = ".csv")
  audit <- tibble::tibble(
    section         = "intro",
    citation_key    = "mock2024",
    paraphrase      = "beaver dams reduce summer stream temperatures",
    quote           = "Already reviewed text.",
    claim_type      = NA_character_,
    page_or_section = "99",
    verified        = "yes",
    notes           = NA_character_
  )
  readr::write_excel_csv(audit, tmp_csv, na = "")

  mock_src <- tibble::tibble(
    doc_index    = 1L,
    content_type = "paragraph",
    style_name   = "Normal",
    text         = "Beaver dams moderate summer stream temperatures.",
    level        = NA_integer_
  )

  result <- crd_aud_fill_src(tmp_csv, mock_src, citation_key = "mock2024")

  # Should not have been overwritten
  expect_equal(result$verified[1L], "yes")
  expect_equal(result$quote[1L], "Already reviewed text.")
  unlink(tmp_csv)
})

# ---------------------------------------------------------------------------
# crd_aud_upd tests
# ---------------------------------------------------------------------------

# Helper — write toy Rmd files and an initial audit CSV
setup_upd_test <- function() {
  rmd_dir <- tempfile("rmd_")
  dir.create(rmd_dir)

  writeLines(c(
    "# Intro {#intro}",
    "",
    "Beaver dams reduce stream temperatures [@jones2019].",
    "",
    "Embeddedness exceeded 25% at most sites [@smith2020]."
  ), file.path(rmd_dir, "0100-intro.Rmd"))

  audit_file <- tempfile("audit_", fileext = ".csv")
  suppressMessages(crd_aud_write(rmd_dir = rmd_dir, out_file = audit_file))

  list(rmd_dir = rmd_dir, audit_file = audit_file)
}

test_that("crd_aud_upd preserves manual columns for unchanged rows", {
  env <- setup_upd_test()

  # Simulate manual review on the existing CSV
  d <- readr::read_csv(env$audit_file, show_col_types = FALSE)
  d$verified[1] <- "yes"
  d$notes[1] <- "confirmed manually"
  d$quote[1] <- "Beaver dams moderate summer stream temperatures."
  readr::write_csv(d, env$audit_file, na = "")

  # Re-run update — Rmd unchanged, so paraphrases match exactly
  result <- suppressMessages(
    crd_aud_upd(env$audit_file, rmd_dir = env$rmd_dir)
  )

  row1 <- result[result$citation_key == "jones2019", ]
  expect_equal(row1$verified, "yes")
  expect_equal(row1$notes, "confirmed manually")
  expect_equal(row1$quote, "Beaver dams moderate summer stream temperatures.")

  unlink(env$rmd_dir, recursive = TRUE)
  unlink(env$audit_file)
})

test_that("crd_aud_upd adds new rows with blank manual columns", {
  env <- setup_upd_test()

  # Add a new citation to the Rmd
  writeLines(c(
    "# Intro {#intro}",
    "",
    "Beaver dams reduce stream temperatures [@jones2019].",
    "",
    "Embeddedness exceeded 25% at most sites [@smith2020].",
    "",
    "Road density correlates with habitat degradation [@doe2021HabitatLoss]."
  ), file.path(env$rmd_dir, "0100-intro.Rmd"))

  result <- suppressMessages(
    crd_aud_upd(env$audit_file, rmd_dir = env$rmd_dir)
  )

  expect_equal(nrow(result), 3L)
  new_row <- result[result$citation_key == "doe2021HabitatLoss", ]
  expect_true(is.na(new_row$verified))
  expect_true(is.na(new_row$quote))

  unlink(env$rmd_dir, recursive = TRUE)
  unlink(env$audit_file)
})

test_that("crd_aud_upd drops rows for deleted citations", {
  env <- setup_upd_test()

  # Remove one citation from the Rmd
  writeLines(c(
    "# Intro {#intro}",
    "",
    "Beaver dams reduce stream temperatures [@jones2019]."
  ), file.path(env$rmd_dir, "0100-intro.Rmd"))

  result <- suppressMessages(
    crd_aud_upd(env$audit_file, rmd_dir = env$rmd_dir)
  )

  expect_equal(nrow(result), 1L)
  expect_equal(result$citation_key, "jones2019")

  unlink(env$rmd_dir, recursive = TRUE)
  unlink(env$audit_file)
})

test_that("crd_aud_upd fuzzy match preserves review for minor rewording", {
  env <- setup_upd_test()

  # Mark first row as reviewed
  d <- readr::read_csv(env$audit_file, show_col_types = FALSE)
  d$verified[1] <- "yes"
  d$notes[1] <- "reviewed"
  d$quote[1] <- "Beaver dams moderate summer stream temperatures."
  readr::write_csv(d, env$audit_file, na = "")

  # Change the paraphrase text slightly — most tokens still overlap
  writeLines(c(
    "# Intro {#intro}",
    "",
    "Beaver dams moderate summer water temperatures [@jones2019].",
    "",
    "Embeddedness exceeded 25% at most sites [@smith2020]."
  ), file.path(env$rmd_dir, "0100-intro.Rmd"))

  result <- suppressMessages(
    crd_aud_upd(env$audit_file, rmd_dir = env$rmd_dir)
  )

  jones_row <- result[result$citation_key == "jones2019", ]
  expect_equal(jones_row$verified, "yes")
  expect_equal(jones_row$notes, "reviewed")
  expect_equal(jones_row$quote, "Beaver dams moderate summer stream temperatures.")
  # Paraphrase text should be updated to the new wording
  expect_true(grepl("water", jones_row$paraphrase))

  unlink(env$rmd_dir, recursive = TRUE)
  unlink(env$audit_file)
})

test_that("crd_aud_upd fuzzy match does not match completely different text", {
  env <- setup_upd_test()

  # Mark first row as reviewed
  d <- readr::read_csv(env$audit_file, show_col_types = FALSE)
  d$verified[1] <- "yes"
  d$notes[1] <- "reviewed"
  readr::write_csv(d, env$audit_file, na = "")

  # Replace with completely unrelated text
  writeLines(c(
    "# Intro {#intro}",
    "",
    "Pacific salmon treaty allocates harvest between nations [@jones2019].",
    "",
    "Embeddedness exceeded 25% at most sites [@smith2020]."
  ), file.path(env$rmd_dir, "0100-intro.Rmd"))

  result <- suppressMessages(
    crd_aud_upd(env$audit_file, rmd_dir = env$rmd_dir)
  )

  jones_row <- result[result$citation_key == "jones2019", ]
  expect_true(is.na(jones_row$verified),
    info = "Completely different paraphrase should not fuzzy match")

  unlink(env$rmd_dir, recursive = TRUE)
  unlink(env$audit_file)
})

test_that("crd_aud_upd fuzzy match respects min_similarity threshold", {
  env <- setup_upd_test()

  # Mark first row as reviewed
  d <- readr::read_csv(env$audit_file, show_col_types = FALSE)
  d$verified[1] <- "yes"
  d$notes[1] <- "reviewed"
  readr::write_csv(d, env$audit_file, na = "")

  # Minor change — would normally fuzzy-match
  writeLines(c(
    "# Intro {#intro}",
    "",
    "Beaver dams moderate summer water temperatures [@jones2019].",
    "",
    "Embeddedness exceeded 25% at most sites [@smith2020]."
  ), file.path(env$rmd_dir, "0100-intro.Rmd"))

  # Set min_similarity = 1 to disable fuzzy matching
  result <- suppressMessages(
    crd_aud_upd(env$audit_file, rmd_dir = env$rmd_dir, min_similarity = 1)
  )

  jones_row <- result[result$citation_key == "jones2019", ]
  expect_true(is.na(jones_row$verified),
    info = "min_similarity=1 should disable fuzzy matching")

  unlink(env$rmd_dir, recursive = TRUE)
  unlink(env$audit_file)
})

test_that("crd_aud_upd produces unique row_id values", {
  env <- setup_upd_test()

  # Run update twice to simulate repeated use
  suppressMessages(crd_aud_upd(env$audit_file, rmd_dir = env$rmd_dir))
  result <- suppressMessages(
    crd_aud_upd(env$audit_file, rmd_dir = env$rmd_dir)
  )

  expect_true("row_id" %in% names(result))
  expect_equal(length(unique(result$row_id)), nrow(result),
    info = "row_id must be unique across all rows")

  unlink(env$rmd_dir, recursive = TRUE)
  unlink(env$audit_file)
})

# ---------------------------------------------------------------------------
# crd_aud_fill_src candidate_quotes tests
# ---------------------------------------------------------------------------

test_that("crd_aud_fill_src stores candidate_quotes as valid JSON", {
  tmp_csv <- tempfile(fileext = ".csv")
  audit <- tibble::tibble(
    section         = "intro",
    citation_key    = "mock2024",
    paraphrase      = "beaver dams reduce summer stream temperatures",
    quote           = NA_character_,
    claim_type      = NA_character_,
    page_or_section = NA_character_,
    verified        = NA_character_,
    notes           = NA_character_
  )
  readr::write_excel_csv(audit, tmp_csv, na = "")

  mock_src <- tibble::tibble(
    doc_index    = 1L:3L,
    content_type = "paragraph",
    style_name   = "Normal",
    text         = c(
      "Beaver dams moderate summer stream temperatures by increasing hyporheic exchange.",
      "Road density is a common metric of watershed disturbance.",
      "Salmon return to their natal streams to spawn."
    ),
    level        = NA_integer_
  )

  result <- crd_aud_fill_src(tmp_csv, mock_src, citation_key = "mock2024")

  expect_true("candidate_quotes" %in% names(result))
  expect_false(is.na(result$candidate_quotes[1L]))

  cands <- jsonlite::fromJSON(result$candidate_quotes[1L])
  expect_true(all(c("rank", "score", "location", "text") %in% names(cands)))
  expect_true(nrow(cands) >= 1L)
  expect_equal(cands$rank[1L], 1L)

  unlink(tmp_csv)
})

test_that("crd_aud_fill_src candidate_quotes is NA for no_match rows", {
  tmp_csv <- tempfile(fileext = ".csv")
  audit <- tibble::tibble(
    section         = "intro",
    citation_key    = "mock2024",
    paraphrase      = "xyzzy frobble snorkel wubble unrelated",
    quote           = NA_character_,
    claim_type      = NA_character_,
    page_or_section = NA_character_,
    verified        = NA_character_,
    notes           = NA_character_
  )
  readr::write_excel_csv(audit, tmp_csv, na = "")

  mock_src <- tibble::tibble(
    doc_index    = 1L,
    content_type = "paragraph",
    style_name   = "Normal",
    text         = "Salmon return to their natal streams to spawn.",
    level        = NA_integer_
  )

  result <- crd_aud_fill_src(tmp_csv, mock_src, citation_key = "mock2024",
                              min_score = 0.9)
  expect_true(is.na(result$candidate_quotes[1L]))
  unlink(tmp_csv)
})

test_that("crd_aud_upd preserves candidate_quotes through fuzzy join", {
  env <- setup_upd_test()

  # Simulate a fill_src result with candidate_quotes
  d <- readr::read_csv(env$audit_file, show_col_types = FALSE)
  d$verified[1] <- "auto"
  d$quote[1] <- "Beaver dams moderate summer stream temperatures."
  d$candidate_quotes <- NA_character_
  d$candidate_quotes[1] <- jsonlite::toJSON(
    data.frame(rank = 1L, score = 0.8, location = "1", text = "Beaver dams text",
               stringsAsFactors = FALSE),
    auto_unbox = TRUE
  )
  readr::write_csv(d, env$audit_file, na = "")

  # Minor paraphrase change to trigger fuzzy match
  writeLines(c(
    "# Intro {#intro}",
    "",
    "Beaver dams moderate summer water temperatures [@jones2019].",
    "",
    "Embeddedness exceeded 25% at most sites [@smith2020]."
  ), file.path(env$rmd_dir, "0100-intro.Rmd"))

  result <- suppressMessages(
    crd_aud_upd(env$audit_file, rmd_dir = env$rmd_dir)
  )

  jones_row <- result[result$citation_key == "jones2019", ]
  expect_equal(jones_row$verified, "auto")
  expect_false(is.na(jones_row$candidate_quotes))

  unlink(env$rmd_dir, recursive = TRUE)
  unlink(env$audit_file)
})

# ---------------------------------------------------------------------------
# crd_aud_fill_src tests (existing)
# ---------------------------------------------------------------------------

test_that("crd_aud_fill_src type checks", {
  expect_error(crd_aud_fill_src(123, tibble::tibble(), "key"))
  expect_error(crd_aud_fill_src("nonexistent.csv", tibble::tibble(), "key"))
  tmp_csv <- tempfile(fileext = ".csv")
  readr::write_excel_csv(tibble::tibble(citation_key = "x"), tmp_csv)
  expect_error(crd_aud_fill_src(tmp_csv, tibble::tibble(x = 1L), "key"))
  unlink(tmp_csv)
})

# --- upgrading an audit built from hard-wrapped Rmd (#36) --------------------

# An audit written before paragraphs were joined holds the one line a key sat
# on. After the upgrade the same Rmd yields the whole sentence; the review
# done against the old line must survive the update.
setup_wrapped_upd_test <- function(old_paraphrase) {
  rmd_dir <- tempfile("rmd_")
  dir.create(rmd_dir)
  writeLines(c(
    "# Intro {#intro}",
    "",
    "Agriculture is a primary driver of degraded spawning gravel quality and altered",
    "hydrology across the lower basin [@smith2020SalmonHabitat]."
  ), file.path(rmd_dir, "0100-intro.Rmd"))
  audit_file <- tempfile("audit_", fileext = ".csv")
  readr::write_csv(tibble::tibble(
    section = "intro", citation_key = "smith2020SalmonHabitat",
    verified = "yes", notes = "checked against p. 12",
    paraphrase = old_paraphrase, quote = NA_character_,
    claim_type = NA_character_, page_or_section = "12", row_id = 1L
  ), audit_file, na = "")
  list(rmd_dir = rmd_dir, audit_file = audit_file)
}

test_that("crd_aud_upd keeps a review made against a hard-wrapped line", {
  env <- setup_wrapped_upd_test(
    "hydrology across the lower basin [@smith2020SalmonHabitat]."
  )
  on.exit(unlink(c(env$rmd_dir, env$audit_file), recursive = TRUE))

  result <- suppressMessages(crd_aud_upd(env$audit_file, rmd_dir = env$rmd_dir))

  expect_equal(nrow(result), 1L)
  expect_match(result$paraphrase, "^Agriculture is a primary driver")
  expect_equal(result$verified, "yes")
  expect_equal(result$notes, "checked against p. 12")
})

test_that("crd_aud_upd does not carry a review to a sentence that only shares words", {
  env <- setup_wrapped_upd_test(
    "Agriculture is described elsewhere in the report [@smith2020SalmonHabitat]."
  )
  on.exit(unlink(c(env$rmd_dir, env$audit_file), recursive = TRUE))

  # The old review matches nothing, so the first update names it instead
  expect_warning(
    result <- suppressMessages(crd_aud_upd(env$audit_file, rmd_dir = env$rmd_dir)),
    "not carried"
  )

  expect_true(is.na(result$verified))
})

# --- crd_aud_verify_abstract on no_match rows (#9) ---------------------------

toy_zotero_dir <- function() system.file("extdata", package = "cred")

write_abstract_audit <- function() {
  audit_file <- tempfile("audit_", fileext = ".csv")
  readr::write_csv(tibble::tibble(
    section = "intro",
    citation_key = c("smith2020SalmonHabitat", "smith2020SalmonHabitat",
                     "smith2020SalmonHabitat", "nosuch2000NoAbstract", "doe2021NoFile"),
    verified = c("no_match", "no_match", "no", "no_match", NA),
    notes = NA_character_,
    paraphrase = c(
      "Spawning substrate embeddedness and stream temperature limit chinook salmon habitat quality.",
      "The Pacific Salmon Treaty allocates harvest between Canada and the United States.",
      "Spawning substrate embeddedness and stream temperature limit chinook salmon habitat quality.",
      "Spawning substrate embeddedness limits chinook salmon habitat quality.",
      "Elevated summer stream temperatures limit rearing area for juvenile chinook salmonids."
    ),
    quote = NA_character_, claim_type = NA_character_,
    page_or_section = NA_character_, row_id = 1:5
  ), audit_file, na = "")
  audit_file
}

test_that("crd_aud_verify_abstract checks no_match rows without changing their verdict", {
  audit_file <- write_abstract_audit()
  on.exit(unlink(audit_file))

  res <- suppressWarnings(suppressMessages(
    crd_aud_verify_abstract(audit_file, zotero_dir = toy_zotero_dir(), library = "user")
  ))

  expect_equal(res$abstract_check, c("ok", "fail", NA, "no_abstract", NA))
  expect_equal(res$verified, c("no_match", "no_match", "no", "no_match", "abstract_match"))
  expect_true(all(is.na(res$quote[1:4])))
  expect_true(all(is.na(res$page_or_section[1:4])))
  # Written to the CSV, in its canonical place after review_flag's slot
  d <- readr::read_csv(audit_file, show_col_types = FALSE)
  expect_equal(d$abstract_check, res$abstract_check)
})

test_that("crd_aud_verify_abstract(check_no_match = FALSE) leaves no_match rows alone", {
  audit_file <- write_abstract_audit()
  on.exit(unlink(audit_file))

  res <- suppressWarnings(suppressMessages(crd_aud_verify_abstract(
    audit_file, zotero_dir = toy_zotero_dir(), library = "user", check_no_match = FALSE
  )))

  expect_false("abstract_check" %in% names(res))
  expect_equal(res$verified[5], "abstract_match")
})

test_that("crd_aud_verify_abstract re-checks a no_match row only under overwrite_verified", {
  audit_file <- write_abstract_audit()
  on.exit(unlink(audit_file))
  d <- readr::read_csv(audit_file, show_col_types = FALSE)
  d$abstract_check <- c("fail", NA, NA, NA, NA)
  readr::write_csv(d, audit_file, na = "")

  res <- suppressWarnings(suppressMessages(
    crd_aud_verify_abstract(audit_file, zotero_dir = toy_zotero_dir(), library = "user")
  ))
  expect_equal(res$abstract_check[1], "fail")

  res <- suppressWarnings(suppressMessages(crd_aud_verify_abstract(
    audit_file, zotero_dir = toy_zotero_dir(), library = "user", overwrite_verified = TRUE
  )))
  expect_equal(res$abstract_check[1], "ok")
})

test_that("crd_aud_upd keeps abstract_check", {
  env <- setup_upd_test()
  on.exit(unlink(c(env$rmd_dir, env$audit_file), recursive = TRUE))
  d <- readr::read_csv(env$audit_file, show_col_types = FALSE)
  d$verified <- "no_match"
  d$abstract_check <- c("ok", "fail")
  readr::write_csv(d, env$audit_file, na = "")

  result <- suppressMessages(crd_aud_upd(env$audit_file, rmd_dir = env$rmd_dir))

  expect_equal(result$abstract_check[match(d$citation_key, result$citation_key)],
               c("ok", "fail"))
})

# --- claim_group (#21) -------------------------------------------------------

write_group_rmd <- function(rmd_dir, intro, methods = NULL) {
  writeLines(c("# Intro", "", intro), file.path(rmd_dir, "0100-intro.Rmd"))
  if (!is.null(methods))
    writeLines(c("# Methods", "", methods), file.path(rmd_dir, "0200-methods.Rmd"))
}

test_that("crd_aud_write groups the rows of one multi-citation sentence", {
  rmd_dir <- tempfile("rmd_")
  dir.create(rmd_dir)
  out <- tempfile(fileext = ".csv")
  on.exit(unlink(c(rmd_dir, out), recursive = TRUE))
  shared <- "Agriculture degrades spawning gravel [@remington1996; @remington2001; @rabnett2005]."
  write_group_rmd(rmd_dir,
    c("Beaver dams reduce stream temperatures [@jones2019].", "", shared),
    methods = shared)

  res <- suppressMessages(crd_aud_write(rmd_dir, out_file = out))

  expect_type(res$claim_group, "integer")
  expect_equal(res$claim_group, c(1L, 2L, 2L, 2L, 3L, 3L, 3L))
  expect_equal(res$section, rep(c("intro", "methods"), c(4L, 3L)))
  d <- readr::read_csv(out, show_col_types = FALSE)
  expect_equal(names(d)[1:2], c("section", "claim_group"))
})

test_that("crd_aud_upd keeps existing claim_group ids and numbers new groups after them", {
  rmd_dir <- tempfile("rmd_")
  dir.create(rmd_dir)
  out <- tempfile(fileext = ".csv")
  on.exit(unlink(c(rmd_dir, out), recursive = TRUE))
  a <- "Beaver dams reduce stream temperatures [@jones2019; @smith2020]."
  b <- "Embeddedness exceeded 25% at most sites [@smith2020]."
  write_group_rmd(rmd_dir, c(a, "", b))
  suppressMessages(crd_aud_write(rmd_dir, out_file = out))

  # A new claim lands before both existing ones
  write_group_rmd(rmd_dir, c("Road density predicts sediment load [@doe2021x].", "", a, "", b))
  res <- suppressMessages(crd_aud_upd(out, rmd_dir = rmd_dir))

  grp <- function(p) unique(res$claim_group[startsWith(res$paraphrase, p)])
  expect_equal(grp("Beaver"), 1L)
  expect_equal(grp("Embeddedness"), 2L)
  expect_equal(grp("Road"), 3L)
  expect_type(res$claim_group, "integer")
})

test_that("crd_aud_upd keeps a reworded group's id when its review is fuzzy-matched", {
  rmd_dir <- tempfile("rmd_")
  dir.create(rmd_dir)
  out <- tempfile(fileext = ".csv")
  on.exit(unlink(c(rmd_dir, out), recursive = TRUE))
  write_group_rmd(rmd_dir, c(
    "Embeddedness exceeded 25% at most sites [@smith2020].", "",
    "Beaver dams reduce summer stream temperatures [@jones2019; @smith2020]."
  ))
  suppressMessages(crd_aud_write(rmd_dir, out_file = out))
  d <- readr::read_csv(out, show_col_types = FALSE)
  d$verified[d$claim_group == 2L] <- "yes"
  readr::write_csv(d, out, na = "")

  write_group_rmd(rmd_dir, c(
    "Embeddedness exceeded 25% at most sites [@smith2020].", "",
    "Beaver dams reduce summer water temperatures [@jones2019; @smith2020]."
  ))
  res <- suppressMessages(crd_aud_upd(out, rmd_dir = rmd_dir))

  beaver <- res[startsWith(res$paraphrase, "Beaver"), ]
  expect_equal(beaver$verified, c("yes", "yes"))
  expect_equal(beaver$claim_group, c(2L, 2L))
})

test_that("crd_aud_upd gives one id per fresh group when an old group splits", {
  rmd_dir <- tempfile("rmd_")
  dir.create(rmd_dir)
  out <- tempfile(fileext = ".csv")
  on.exit(unlink(c(rmd_dir, out), recursive = TRUE))
  write_group_rmd(rmd_dir, "Beaver dams reduce summer stream temperatures [@jones2019; @smith2020].")
  suppressMessages(crd_aud_write(rmd_dir, out_file = out))
  d <- readr::read_csv(out, show_col_types = FALSE)
  d$verified <- "yes"
  readr::write_csv(d, out, na = "")

  # Each citation now sits on its own, slightly reworded, sentence
  write_group_rmd(rmd_dir, c(
    "Beaver dams reduce summer stream temperatures in small creeks [@jones2019].", "",
    "Beaver dams reduce summer stream temperatures in large rivers [@smith2020]."
  ))
  res <- suppressMessages(crd_aud_upd(out, rmd_dir = rmd_dir))

  expect_equal(res$claim_group, c(1L, 2L))
})

test_that("crd_aud_upd numbers groups in an audit written before claim_group existed", {
  env <- setup_upd_test()
  on.exit(unlink(c(env$rmd_dir, env$audit_file), recursive = TRUE))
  d <- readr::read_csv(env$audit_file, show_col_types = FALSE)
  d$claim_group <- NULL
  readr::write_csv(d, env$audit_file, na = "")

  res <- suppressMessages(crd_aud_upd(env$audit_file, rmd_dir = env$rmd_dir))

  expect_equal(res$claim_group, c(1L, 2L))
})

# --- plan review: migration and fuzzy-join fixes -----------------------------

test_that("crd_aud_upd keeps a review made against a line that ran on into the next sentence", {
  rmd_dir <- tempfile("rmd_")
  dir.create(rmd_dir)
  audit_file <- tempfile("audit_", fileext = ".csv")
  on.exit(unlink(c(rmd_dir, audit_file), recursive = TRUE))
  key_line <- "hydrology across the lower basin [@smith2020SalmonHabitat]. Beaver dams were"
  writeLines(c(
    "# Intro {#intro}", "",
    "Agriculture is a primary driver of degraded spawning gravel quality and altered",
    key_line,
    "common on the tributaries."
  ), file.path(rmd_dir, "0100-intro.Rmd"))
  # What the line-by-line extractor wrote before paragraphs were joined
  old <- crd_sent_ext_key(key_line, "smith2020SalmonHabitat")
  expect_equal(old, key_line)
  readr::write_csv(tibble::tibble(
    section = "intro", citation_key = "smith2020SalmonHabitat", verified = "yes",
    notes = "checked", paraphrase = old, quote = "a passage", claim_type = NA_character_,
    page_or_section = "12", row_id = 1L
  ), audit_file, na = "")

  res <- suppressMessages(crd_aud_upd(audit_file, rmd_dir = rmd_dir))

  expect_match(res$paraphrase, "^Agriculture")
  expect_equal(res$verified, "yes")
  expect_equal(res$notes, "checked")
  expect_equal(res$quote, "a passage")
})

test_that("crd_aud_upd clears a machine verdict carried from a hard-wrapped line", {
  env <- setup_wrapped_upd_test(
    "hydrology across the lower basin [@smith2020SalmonHabitat]."
  )
  on.exit(unlink(c(env$rmd_dir, env$audit_file), recursive = TRUE))
  d <- readr::read_csv(env$audit_file, show_col_types = FALSE)
  d$verified <- "auto"
  d$notes <- "look again"
  d$quote <- "an unrelated passage matched against the fragment"
  d$candidate_quotes <- "[{\"rank\":1}]"
  readr::write_csv(d, env$audit_file, na = "")

  res <- suppressMessages(crd_aud_upd(env$audit_file, rmd_dir = env$rmd_dir))

  expect_match(res$paraphrase, "^Agriculture")
  expect_true(is.na(res$verified))
  expect_true(is.na(res$quote))
  expect_true(is.na(res$page_or_section))
  expect_true(is.na(res$candidate_quotes))
  expect_equal(res$notes, "look again")
})

test_that("crd_aud_upd does not hand one row's review to an unreviewed neighbour", {
  rmd_dir <- tempfile("rmd_")
  dir.create(rmd_dir)
  out <- tempfile(fileext = ".csv")
  on.exit(unlink(c(rmd_dir, out), recursive = TRUE))
  writeLines(c("# Intro", "",
    "Beaver dams cool small streams in summer [@jones2019].", "",
    "Beaver dams cool small streams in winter [@jones2019]."
  ), file.path(rmd_dir, "0100-intro.Rmd"))
  suppressMessages(crd_aud_write(rmd_dir, out_file = out))
  d <- readr::read_csv(out, show_col_types = FALSE)
  d$verified[1] <- "yes"
  d$notes[1] <- "summer only"
  readr::write_csv(d, out, na = "")

  res <- suppressMessages(crd_aud_upd(out, rmd_dir = rmd_dir))

  expect_equal(res$verified, c("yes", NA))
  expect_equal(res$notes, c("summer only", NA))
})

test_that("crd_aud_upd uses each existing review once", {
  rmd_dir <- tempfile("rmd_")
  dir.create(rmd_dir)
  out <- tempfile(fileext = ".csv")
  on.exit(unlink(c(rmd_dir, out), recursive = TRUE))
  writeLines(c("# Intro", "", "Beaver dams cool small streams in summer [@jones2019]."),
             file.path(rmd_dir, "0100-intro.Rmd"))
  suppressMessages(crd_aud_write(rmd_dir, out_file = out))
  d <- readr::read_csv(out, show_col_types = FALSE)
  d$verified <- "yes"
  readr::write_csv(d, out, na = "")

  # The sentence is reworded twice over: both could fuzzy-match the one review
  writeLines(c("# Intro", "",
    "Beaver dams cool small streams in late summer [@jones2019].", "",
    "Beaver dams cool small streams in early summer [@jones2019]."
  ), file.path(rmd_dir, "0100-intro.Rmd"))
  # Both reworded sentences want the one review: neither gets it, and it is named
  expect_warning(res <- suppressMessages(crd_aud_upd(out, rmd_dir = rmd_dir)),
                 "more than one")

  expect_equal(sum(res$verified == "yes", na.rm = TRUE), 0L)
})

test_that("crd_aud_upd gives a merged claim the number most of its rows carried", {
  rmd_dir <- tempfile("rmd_")
  dir.create(rmd_dir)
  out <- tempfile(fileext = ".csv")
  on.exit(unlink(c(rmd_dir, out), recursive = TRUE))
  writeLines(c("# Intro", "",
    "Beaver dams cool small streams in summer [@jones2019; @smith2020].", "",
    "Beaver dams cool small streams in summer months [@doe2021x]."
  ), file.path(rmd_dir, "0100-intro.Rmd"))
  suppressMessages(crd_aud_write(rmd_dir, out_file = out))
  d <- readr::read_csv(out, show_col_types = FALSE)
  d$claim_group <- c(12L, 12L, 3L)
  d$verified <- "yes"
  readr::write_csv(d, out, na = "")

  # The two claims become one sentence citing all three sources
  writeLines(c("# Intro", "",
    "Beaver dams cool small streams in summer [@jones2019; @smith2020; @doe2021x]."
  ), file.path(rmd_dir, "0100-intro.Rmd"))
  res <- suppressMessages(crd_aud_upd(out, rmd_dir = rmd_dir))

  expect_equal(res$claim_group, c(12L, 12L, 12L))
  expect_type(res$claim_group, "integer")
})

test_that("crd_aud_verify_abstract clears the score of each row it changes", {
  audit_file <- write_abstract_audit()
  on.exit(unlink(audit_file))
  suppressMessages(crd_aud_score(audit_file))
  before <- readr::read_csv(audit_file, show_col_types = FALSE)
  expect_false(anyNA(before$review_score))

  suppressWarnings(suppressMessages(
    crd_aud_verify_abstract(audit_file, zotero_dir = toy_zotero_dir(), library = "user")
  ))
  after <- readr::read_csv(audit_file, show_col_types = FALSE)
  changed <- c(1L, 2L, 4L, 5L)   # three no_match rows checked, one NA row matched
  expect_true(all(is.na(after$review_score[changed])))
  expect_true(all(is.na(after$review_flag[changed])))
  expect_equal(after$review_score[3], before$review_score[3])   # human row

  rescored <- suppressMessages(crd_aud_score(audit_file))
  expect_equal(rescored$review_flag[1], "no_match_abstract_ok")
})

# --- code-check round 1 ------------------------------------------------------

test_that("crd_aud_verify_abstract(check_no_match = FALSE) copes with an NA row lacking an abstract", {
  audit_file <- tempfile("audit_", fileext = ".csv")
  on.exit(unlink(audit_file))
  readr::write_csv(tibble::tibble(
    section = "intro", citation_key = c("nosuch2000NoAbstract", "doe2021NoFile"),
    verified = NA_character_, notes = NA_character_,
    paraphrase = c("Spawning substrate embeddedness limits chinook salmon habitat quality.",
                   "Elevated summer stream temperatures limit rearing area for juvenile chinook salmonids."),
    quote = NA_character_, claim_type = NA_character_, page_or_section = NA_character_,
    row_id = 1:2
  ), audit_file, na = "")

  res <- suppressWarnings(suppressMessages(crd_aud_verify_abstract(
    audit_file, zotero_dir = toy_zotero_dir(), library = "user", check_no_match = FALSE
  )))

  expect_equal(res$verified, c(NA, "abstract_match"))
  expect_false("abstract_check" %in% names(res))
})

# Two old rows, one per line a key sat on, become one row for the sentence
# the two lines hold (one sentence, so the two rows are two lines of one
# claim, not two claims: #65 gives two sentences a row each)
setup_two_line_upd <- function(verdicts, notes) {
  rmd_dir <- tempfile("rmd_")
  dir.create(rmd_dir)
  lines <- c(
    "Gravel quality declined in the lower reaches [@smith2020SalmonHabitat], and fine sediment",
    "from roads was the main source [@smith2020SalmonHabitat]."
  )
  writeLines(c("# Intro {#intro}", "", lines), file.path(rmd_dir, "0100-intro.Rmd"))
  audit_file <- tempfile("audit_", fileext = ".csv")
  readr::write_csv(tibble::tibble(
    section = "intro", citation_key = "smith2020SalmonHabitat",
    verified = verdicts, notes = notes,
    paraphrase = vapply(lines, crd_sent_ext_key, "", key = "smith2020SalmonHabitat",
                        USE.NAMES = FALSE),
    quote = c("passage one", "passage two"), claim_type = NA_character_,
    page_or_section = c("3", "4"), row_id = 1:2
  ), audit_file, na = "")
  list(rmd_dir = rmd_dir, audit_file = audit_file)
}

test_that("crd_aud_upd does not pick between conflicting reviews of one merged paragraph", {
  env <- setup_two_line_upd(c("yes", "no"), c(NA, "gravel claim not in source"))
  on.exit(unlink(c(env$rmd_dir, env$audit_file), recursive = TRUE))

  expect_warning(
    res <- suppressMessages(crd_aud_upd(env$audit_file, rmd_dir = env$rmd_dir)),
    "conflicting or partial"
  )

  expect_equal(nrow(res), 1L)
  expect_true(is.na(res$verified))
  expect_true(is.na(res$quote))
  expect_match(res$notes, "gravel claim not in source", fixed = TRUE)
})

test_that("crd_aud_upd carries agreeing reviews of one merged paragraph", {
  env <- setup_two_line_upd(c("yes", "yes"), c("first", "second"))
  on.exit(unlink(c(env$rmd_dir, env$audit_file), recursive = TRUE))

  res <- suppressMessages(crd_aud_upd(env$audit_file, rmd_dir = env$rmd_dir))

  expect_equal(res$verified, "yes")
  expect_equal(res$notes, "first | second")
})

# --- code-check round 2 ------------------------------------------------------

test_that("crd_aud_upd leaves a merged row unreviewed when only some of its lines were reviewed", {
  env <- setup_two_line_upd(c("yes", NA), c(NA, NA))
  on.exit(unlink(c(env$rmd_dir, env$audit_file), recursive = TRUE))

  expect_warning(
    res <- suppressMessages(crd_aud_upd(env$audit_file, rmd_dir = env$rmd_dir)),
    "conflicting or partial"
  )
  expect_true(is.na(res$verified))
})

test_that("crd_aud_upd keeps every merged row's quote, location and claim type", {
  env <- setup_two_line_upd(c("yes", "yes"), c(NA, NA))
  on.exit(unlink(c(env$rmd_dir, env$audit_file), recursive = TRUE))
  d <- readr::read_csv(env$audit_file, show_col_types = FALSE)
  d$claim_type <- c(NA, "statistic")
  readr::write_csv(d, env$audit_file, na = "")

  res <- suppressMessages(crd_aud_upd(env$audit_file, rmd_dir = env$rmd_dir))

  expect_equal(res$verified, "yes")
  expect_equal(res$quote, "passage one | passage two")
  expect_equal(res$page_or_section, "3; 4")
  expect_equal(res$claim_type, "statistic")
})

# --- code-check round 3 ------------------------------------------------------

# crd_aud_upd() with every warning it raised collected, not only the first
upd_collect <- function(out, rmd_dir) {
  w <- character()
  res <- withCallingHandlers(
    suppressMessages(crd_aud_upd(out, rmd_dir = rmd_dir)),
    warning = function(x) {
      w <<- c(w, conditionMessage(x))
      invokeRestart("muffleWarning")
    }
  )
  list(res = res, warnings = paste(w, collapse = "\n"))
}

test_that("crd_aud_upd weighs an edited line's old review before carrying a verdict", {
  env <- setup_two_line_upd(c("yes", "no"), c(NA, "absent claim wrong"))
  on.exit(unlink(c(env$rmd_dir, env$audit_file), recursive = TRUE))
  # Line 2 is edited by one word after the audit was written
  writeLines(c("# Intro {#intro}", "",
    "Gravel quality declined in the lower reaches [@smith2020SalmonHabitat], and fine sediment",
    "from forest roads was the main source [@smith2020SalmonHabitat]."
  ), file.path(env$rmd_dir, "0100-intro.Rmd"))

  u <- upd_collect(env$audit_file, env$rmd_dir)
  expect_true(is.na(u$res$verified))
  expect_match(u$warnings, "conflicting or partial")
  # The edited line's old row matched nothing exactly; its review is named
  expect_match(u$warnings, "smith2020SalmonHabitat (no)", fixed = TRUE)
})

test_that("crd_aud_upd weighs every line's old review when both lines were edited", {
  env <- setup_two_line_upd(c("yes", "no"), c(NA, "absent claim wrong"))
  on.exit(unlink(c(env$rmd_dir, env$audit_file), recursive = TRUE))
  writeLines(c("# Intro {#intro}", "",
    "Gravel quality declined in the lowest reaches [@smith2020SalmonHabitat], and fine sediment",
    "from forest roads was the main source [@smith2020SalmonHabitat]."
  ), file.path(env$rmd_dir, "0100-intro.Rmd"))

  u <- upd_collect(env$audit_file, env$rmd_dir)
  expect_true(is.na(u$res$verified))
  expect_match(u$warnings, "smith2020SalmonHabitat (yes)", fixed = TRUE)
  expect_match(u$warnings, "smith2020SalmonHabitat (no)", fixed = TRUE)
})

test_that("crd_aud_upd leaves a lightly edited wrapped paragraph for review, naming its reviews", {
  env <- setup_two_line_upd(c("yes", "yes"), c("first", "second"))
  on.exit(unlink(c(env$rmd_dir, env$audit_file), recursive = TRUE))
  writeLines(c("# Intro {#intro}", "",
    "Gravel quality declined in the lower reaches [@smith2020SalmonHabitat], and fine sediment",
    "from forest roads was the main source [@smith2020SalmonHabitat]."
  ), file.path(env$rmd_dir, "0100-intro.Rmd"))

  u <- upd_collect(env$audit_file, env$rmd_dir)
  expect_true(is.na(u$res$verified))
  expect_match(u$warnings, "smith2020SalmonHabitat (yes)", fixed = TRUE)
})

test_that("crd_aud_upd weighs both paragraphs of a sentence repeated in one section", {
  rmd_dir <- tempfile("rmd_")
  dir.create(rmd_dir)
  audit_file <- tempfile("audit_", fileext = ".csv")
  on.exit(unlink(c(rmd_dir, audit_file), recursive = TRUE))
  # One sentence, wrapped at two different points in two paragraphs
  a <- c("Fine sediment from roads is the main source of", "gravel decline [@smith2020SalmonHabitat].")
  b <- c("Fine sediment from roads is the main", "source of gravel decline [@smith2020SalmonHabitat].")
  writeLines(c("# Intro {#intro}", "", a, "", b), file.path(rmd_dir, "0100-intro.Rmd"))
  old <- c(a[2], b[2])
  readr::write_csv(tibble::tibble(
    section = "intro", citation_key = "smith2020SalmonHabitat", verified = c("yes", "no"),
    notes = NA_character_, paraphrase = old, quote = NA_character_,
    claim_type = NA_character_, page_or_section = NA_character_, row_id = 1:2
  ), audit_file, na = "")

  expect_warning(
    res <- suppressMessages(crd_aud_upd(audit_file, rmd_dir = rmd_dir)),
    "conflicting or partial"
  )
  expect_equal(nrow(res), 1L)
  expect_true(is.na(res$verified))
})

# --- code-check round 4 ------------------------------------------------------

p1_lines <- c(
  "Juvenile coho rear in beaver ponds during the winter [@smithKey2020] and",
  "grow faster there than in the mainstem channel, which",
  "suggests ponds matter for overwinter survival [@smithKey2020]."
)

write_intro <- function(rmd_dir, lines) {
  writeLines(c("# Intro {#intro}", "", lines), file.path(rmd_dir, "0100-intro.Rmd"))
}

# An audit as cred before 0.11.0 wrote it: a row per line a key sat on, and
# no claim_group column
write_line_audit <- function(audit_file, lines, verdicts) {
  key_lines <- lines[grepl("@smithKey2020", lines, fixed = TRUE)]
  readr::write_csv(tibble::tibble(
    section = "intro", citation_key = "smithKey2020", verified = verdicts,
    notes = NA_character_,
    paraphrase = vapply(key_lines, crd_sent_ext_key, "", key = "smithKey2020",
                        USE.NAMES = FALSE),
    quote = NA_character_, claim_type = NA_character_, page_or_section = NA_character_,
    row_id = seq_along(key_lines)
  ), audit_file, na = "")
}

test_that("an edited sentence citing its key twice is not matched by similarity", {
  rmd_dir <- tempfile("rmd_")
  dir.create(rmd_dir)
  out <- tempfile(fileext = ".csv")
  on.exit(unlink(c(rmd_dir, out), recursive = TRUE))
  write_intro(rmd_dir, p1_lines)
  suppressMessages(crd_aud_write(rmd_dir, out_file = out))
  d <- readr::read_csv(out, show_col_types = FALSE)
  d$verified <- "auto"
  d$quote <- "a passage"
  d$candidate_quotes <- "[{\"rank\":1}]"
  readr::write_csv(d, out, na = "")

  # An edit to the line that carries no key. Its old row cites the key twice,
  # which a joined pair of sentences from cred 0.11 to 0.13 also does, so the
  # similarity match does not take it (#65): a machine verdict is left for
  # crd_aud_verify_all() to redo, and a human one would be named.
  write_intro(rmd_dir, c(p1_lines[1], sub("faster", "much faster", p1_lines[2]), p1_lines[3]))
  expect_no_warning(res <- suppressMessages(crd_aud_upd(out, rmd_dir = rmd_dir)))

  expect_true(is.na(res$verified))
  expect_true(is.na(res$quote))
})

test_that("crd_aud_upd matches unchanged lines exactly before fuzzy-matching edited ones", {
  rmd_dir <- tempfile("rmd_")
  dir.create(rmd_dir)
  out <- tempfile(fileext = ".csv")
  on.exit(unlink(c(rmd_dir, out), recursive = TRUE))
  write_intro(rmd_dir, p1_lines)
  write_line_audit(out, p1_lines, c("no", "auto"))

  # Line 1 is edited to resemble line 3, which is unchanged
  write_intro(rmd_dir, c("Juvenile ponds matter for overwinter survival [@smithKey2020] and",
                         p1_lines[2:3]))
  u <- upd_collect(out, rmd_dir)
  expect_true(is.na(u$res$verified))
  expect_match(u$warnings, "smithKey2020 (no)", fixed = TRUE)
})

test_that("a joined row whose lines all fail to match takes no fragment's verdict", {
  rmd_dir <- tempfile("rmd_")
  dir.create(rmd_dir)
  out <- tempfile(fileext = ".csv")
  on.exit(unlink(c(rmd_dir, out), recursive = TRUE))
  v1 <- c("Juvenile coho salmon rear in beaver ponds during winter months [@smithKey2020]",
          "growth [@smithKey2020].")
  write_intro(rmd_dir, v1)
  write_line_audit(out, v1, c("yes", "no"))

  write_intro(rmd_dir, c("Juvenile coho salmon rear in beaver ponds during winter months",
                         "where they feed [@smithKey2020]", "and thrive [@smithKey2020]."))
  res <- suppressWarnings(suppressMessages(crd_aud_upd(out, rmd_dir = rmd_dir)))
  expect_true(all(is.na(res$verified)))
})

# --- code-check round 5 ------------------------------------------------------

test_that("a joined row the exact join found still weighs its other lines' old rows", {
  rmd_dir <- tempfile("rmd_")
  dir.create(rmd_dir)
  out <- tempfile(fileext = ".csv")
  on.exit(unlink(c(rmd_dir, out), recursive = TRUE))
  one <- "Fine sediment from roads is the main source of gravel decline [@smithKey2020]."
  wrapped <- c("Fine sediment from roads is the main source of",
               "gravel decline [@smithKey2020].")
  # One sentence twice in a section: once on one line, once hard-wrapped
  write_intro(rmd_dir, c(one, "", wrapped))
  readr::write_csv(tibble::tibble(
    section = "intro", citation_key = "smithKey2020", verified = c("yes", "no"),
    notes = c(NA, "not in source"),
    paraphrase = c(crd_sent_ext_key(one, "smithKey2020"),
                   crd_sent_ext_key(wrapped[2], "smithKey2020")),
    quote = NA_character_, claim_type = NA_character_, page_or_section = NA_character_,
    row_id = 1:2
  ), out, na = "")

  expect_warning(res <- suppressMessages(crd_aud_upd(out, rmd_dir = rmd_dir)),
                 "conflicting or partial")
  expect_equal(nrow(res), 1L)
  expect_true(is.na(res$verified))
  expect_equal(res$notes, "not in source")
})

# --- code-check round 6 ------------------------------------------------------

test_that("a joined row matching a removed one-line copy still weighs its own lines' rows", {
  rmd_dir <- tempfile("rmd_")
  dir.create(rmd_dir)
  out <- tempfile(fileext = ".csv")
  on.exit(unlink(c(rmd_dir, out), recursive = TRUE))
  one <- "Fine sediment from roads is the main source of gravel decline [@smithKey2020]."
  wrapped <- c("Fine sediment from roads is the main source of",
               "gravel decline [@smithKey2020].")
  readr::write_csv(tibble::tibble(
    section = "intro", citation_key = "smithKey2020", verified = c("yes", "no"),
    notes = c(NA, "not in source"),
    paraphrase = c(crd_sent_ext_key(one, "smithKey2020"),
                   crd_sent_ext_key(wrapped[2], "smithKey2020")),
    quote = NA_character_, claim_type = NA_character_, page_or_section = NA_character_,
    row_id = 1:2
  ), out, na = "")
  # The one-line copy is gone; only the wrapped one remains
  write_intro(rmd_dir, wrapped)

  expect_warning(res <- suppressMessages(crd_aud_upd(out, rmd_dir = rmd_dir)),
                 "conflicting or partial")
  expect_true(is.na(res$verified))
  expect_equal(res$notes, "not in source")
})

test_that("a sentence reviewed on one line keeps its review once hard-wrapped", {
  rmd_dir <- tempfile("rmd_")
  dir.create(rmd_dir)
  out <- tempfile(fileext = ".csv")
  on.exit(unlink(c(rmd_dir, out), recursive = TRUE))
  one <- "Fine sediment from roads is the main source of gravel decline [@smithKey2020]."
  readr::write_csv(tibble::tibble(
    section = "intro", citation_key = "smithKey2020", verified = "yes",
    notes = "checked", paraphrase = crd_sent_ext_key(one, "smithKey2020"),
    quote = "a passage", claim_type = NA_character_, page_or_section = "4", row_id = 1L
  ), out, na = "")
  write_intro(rmd_dir, c("Fine sediment from roads is the main source of",
                         "gravel decline [@smithKey2020]."))

  expect_no_warning(res <- suppressMessages(crd_aud_upd(out, rmd_dir = rmd_dir)))
  expect_equal(res$verified, "yes")
  expect_equal(res$quote, "a passage")
  expect_equal(res$notes, "checked")
})

# --- code-check round 7 ------------------------------------------------------

# An audit as cred before 0.11.0 wrote it from `lines`: one row per
# (line, key) occurrence, distinct by paraphrase, no claim_group column.
# `verdict(p)` gives each row's verdict from its paraphrase.
old_line_audit <- function(audit_file, lines, verdict) {
  key_lines <- lines[grepl("@smithKey2020", lines, fixed = TRUE)]
  p <- unique(vapply(key_lines, crd_sent_ext_key, "", key = "smithKey2020",
                     USE.NAMES = FALSE))
  readr::write_csv(tibble::tibble(
    section = "intro", citation_key = "smithKey2020", verified = vapply(p, verdict, ""),
    notes = paste0("note ", seq_along(p)), paraphrase = p,
    quote = paste0("quote ", seq_along(p)), claim_type = NA_character_,
    page_or_section = NA_character_, row_id = seq_along(p)
  ), audit_file, na = "")
}

one_line <- paste(p1_lines, collapse = " ")
tt  <- "Juvenile coho rear in beaver ponds during the winter, then grow faster there than elsewhere [@smithKey2020]."
tt2 <- sub("elsewhere", "in large rivers", tt)

test_that("a line whose old row the exact join took does not fuzzy-take a neighbour's row", {
  for (t_verdict in c("yes", "no")) {
    rmd_dir <- tempfile("rmd_")
    dir.create(rmd_dir)
    out <- tempfile(fileext = ".csv")
    old_line_audit(out, c(one_line, "", p1_lines, "", tt),
                   function(p) if (startsWith(p, "Juvenile coho rear in beaver ponds during the winter,")) t_verdict else "yes")
    write_intro(rmd_dir, c(one_line, "", p1_lines, "", tt2))

    res <- suppressWarnings(suppressMessages(crd_aud_upd(out, rmd_dir = rmd_dir)))

    t_row <- res[grepl("large rivers", res$paraphrase), ]
    expect_equal(t_row$verified, t_verdict, info = t_verdict)
    j_row <- res[startsWith(res$paraphrase, "Juvenile coho rear in beaver ponds during the winter [@"), ]
    expect_equal(j_row$verified, "yes", info = t_verdict)
    expect_false(grepl(t_row$notes, j_row$notes, fixed = TRUE), info = t_verdict)
    unlink(c(rmd_dir, out), recursive = TRUE)
  }
})

test_that("a line shared by two paragraphs does not fuzzy-take a neighbour's row", {
  rmd_dir <- tempfile("rmd_")
  dir.create(rmd_dir)
  out <- tempfile(fileext = ".csv")
  on.exit(unlink(c(rmd_dir, out), recursive = TRUE))
  p2 <- c(p1_lines[1], "spread out along the side channels, where they",
          "feed on drifting insects until spring [@smithKey2020].")
  old_line_audit(out, c(p1_lines, "", p2, "", tt), function(p) "yes")
  write_intro(rmd_dir, c(p1_lines, "", p2, "", tt2))

  res <- suppressWarnings(suppressMessages(crd_aud_upd(out, rmd_dir = rmd_dir)))

  t_row <- res[grepl("large rivers", res$paraphrase), ]
  expect_equal(t_row$verified, "yes")
  expect_false(any(grepl(t_row$notes, res$notes[!grepl("large rivers", res$paraphrase)],
                         fixed = TRUE)))
})

# --- code-check round 8 ------------------------------------------------------

test_that("an edited line of a joined paragraph does not fuzzy-take a neighbour's review", {
  rmd_dir <- tempfile("rmd_")
  dir.create(rmd_dir)
  out <- tempfile(fileext = ".csv")
  on.exit(unlink(c(rmd_dir, out), recursive = TRUE))
  old_line_audit(out, c(p1_lines, "", tt),
                 function(p) if (startsWith(p, "Juvenile coho rear in beaver ponds during the winter,")) "no" else "yes")
  # Line 3 of the paragraph and the neighbouring sentence are both reworded
  write_intro(rmd_dir, c(p1_lines[1:2],
                         "suggests ponds during the winter let fish grow faster [@smithKey2020].",
                         "", tt2))

  u <- upd_collect(out, rmd_dir)

  t_row <- u$res[grepl("large rivers", u$res$paraphrase), ]
  expect_equal(t_row$verified, "no")
  j_row <- u$res[startsWith(u$res$paraphrase, "Juvenile coho rear in beaver ponds during the winter [@"), ]
  expect_true(is.na(j_row$verified))
  expect_false(grepl(t_row$notes, j_row$notes, fixed = TRUE))
})

test_that("a joined row weighs a line's old review that another paragraph absorbed", {
  rmd_dir <- tempfile("rmd_")
  dir.create(rmd_dir)
  out <- tempfile(fileext = ".csv")
  on.exit(unlink(c(rmd_dir, out), recursive = TRUE))
  p2 <- c(p1_lines[1], "spread out along the side channels, where they",
          "feed on drifting insects until spring [@smithKey2020].")
  lines <- c(p2, "", one_line, "", p1_lines)
  # p2 and p1 share their first line, reviewed `no`; the whole sentence `yes`
  old_line_audit(out, lines, function(p) {
    if (startsWith(p, "feed on") || p == crd_sent_ext_key(p1_lines[1], "smithKey2020")) "no" else "yes"
  })
  write_intro(rmd_dir, lines)

  u <- upd_collect(out, rmd_dir)

  p1_row <- u$res[startsWith(u$res$paraphrase, "Juvenile coho rear in beaver ponds during the winter [@smithKey2020] and grow"), ]
  expect_true(is.na(p1_row$verified))
  expect_match(u$warnings, "conflicting or partial")
})

# --- code-check round 9 ------------------------------------------------------

qn <- "Juvenile coho rear in beaver ponds during the winter and spring months [@smithKey2020]."

test_that("the fuzzy match gives an old review wanted by two new rows to neither, and names it", {
  rmd_dir <- tempfile("rmd_")
  dir.create(rmd_dir)
  out <- tempfile(fileext = ".csv")
  on.exit(unlink(c(rmd_dir, out), recursive = TRUE))
  write_intro(rmd_dir, tt)
  suppressMessages(crd_aud_write(rmd_dir, out_file = out))
  d <- readr::read_csv(out, show_col_types = FALSE)
  d$verified <- "no"
  d$notes <- "contradicts source"
  readr::write_csv(d, out, na = "")

  # A new sentence lands before the edited one, and also resembles it
  write_intro(rmd_dir, c(qn, "", tt2))
  expect_warning(res <- suppressMessages(crd_aud_upd(out, rmd_dir = rmd_dir)),
                 "smithKey2020 \\(no\\)")

  expect_true(all(is.na(res$verified)))
  expect_true(all(is.na(res$notes)))
})

test_that("the fuzzy match takes nothing when its best old row is already taken", {
  rmd_dir <- tempfile("rmd_")
  dir.create(rmd_dir)
  out <- tempfile(fileext = ".csv")
  on.exit(unlink(c(rmd_dir, out), recursive = TRUE))
  old_line_audit(out, c(p1_lines, "", tt),
                 function(p) if (startsWith(p, "Juvenile coho rear in beaver ponds during the winter,")) "no" else "yes")
  write_intro(rmd_dir, c(p1_lines, "", qn, "", tt2))

  u <- upd_collect(out, rmd_dir)

  expect_equal(u$res$verified[grepl("large rivers", u$res$paraphrase)], "no")
  expect_true(is.na(u$res$verified[grepl("spring months", u$res$paraphrase)]))
})

# --- code-check round 10 -----------------------------------------------------

# An audit this branch writes, with the given verdicts by paraphrase prefix
new_audit <- function(rmd_dir, out, lines, verdicts) {
  write_intro(rmd_dir, lines)
  suppressMessages(crd_aud_write(rmd_dir, out_file = out))
  d <- readr::read_csv(out, show_col_types = FALSE)
  for (p in names(verdicts)) {
    hit <- startsWith(d$paraphrase, p)
    d$verified[hit] <- verdicts[[p]]
    d$notes[hit] <- paste("note", p)
  }
  readr::write_csv(d, out, na = "")
}

test_that("a short new sentence does not take a review from its edited owner", {
  rmd_dir <- tempfile("rmd_")
  dir.create(rmd_dir)
  out <- tempfile(fileext = ".csv")
  on.exit(unlink(c(rmd_dir, out), recursive = TRUE))
  x <- "Beaver dams slow floods in small valleys each spring [@smithKey2020]."
  new_audit(rmd_dir, out, x, list("Beaver dams slow" = "yes"))

  write_intro(rmd_dir, c(
    "Beaver dams slow floods in small valleys each spring and store sediment behind them [@smithKey2020].",
    "", "Beaver dams slow floods [@smithKey2020]."
  ))
  expect_warning(res <- suppressMessages(crd_aud_upd(out, rmd_dir = rmd_dir)),
                 "smithKey2020 \\(yes\\)")
  expect_true(all(is.na(res$verified)))
})

test_that("a new row whose best match is unreviewed takes no other row's review", {
  rmd_dir <- tempfile("rmd_")
  dir.create(rmd_dir)
  out <- tempfile(fileext = ".csv")
  on.exit(unlink(c(rmd_dir, out), recursive = TRUE))
  y <- "Beaver dams raise water tables in small valleys [@smithKey2020]."
  x <- "Beaver dams slow floods in small valleys each spring [@smithKey2020]."
  new_audit(rmd_dir, out, c(y, "", x), list("Beaver dams slow" = "yes"))

  write_intro(rmd_dir, c(
    y, "",
    "Beaver dams raise water tables in small valleys and slow floods [@smithKey2020].", "",
    "In small valleys, beaver dams slow the spring floods that scour gravel beds downstream [@smithKey2020]."
  ))
  res <- suppressMessages(crd_aud_upd(out, rmd_dir = rmd_dir))

  expect_true(is.na(res$verified[grepl("and slow floods", res$paraphrase)]))
  expect_equal(res$verified[startsWith(res$paraphrase, "In small valleys")], "yes")
})

# --- code-check round 11 -----------------------------------------------------

test_that("a review an edited sentence resembled but could not take is named", {
  rmd_dir <- tempfile("rmd_")
  dir.create(rmd_dir)
  out <- tempfile(fileext = ".csv")
  on.exit(unlink(c(rmd_dir, out), recursive = TRUE))
  y <- "Beaver dams raise water tables in small valleys [@smithKey2020]."
  x <- "Beaver dams slow floods in small valleys each spring [@smithKey2020]."
  new_audit(rmd_dir, out, c(y, "", x), list("Beaver dams slow" = "yes"))

  # The two sentences are merged; the merged one is closest to the unreviewed y
  write_intro(rmd_dir, "Beaver dams raise water tables in small valleys and slow floods [@smithKey2020].")
  expect_warning(res <- suppressMessages(crd_aud_upd(out, rmd_dir = rmd_dir)),
                 "not carried.*smithKey2020 \\(yes\\)")
  expect_true(is.na(res$verified))
})

test_that("a contested old row's notes are named even without a human verdict", {
  rmd_dir <- tempfile("rmd_")
  dir.create(rmd_dir)
  out <- tempfile(fileext = ".csv")
  on.exit(unlink(c(rmd_dir, out), recursive = TRUE))
  x <- "Beaver dams slow floods in small valleys each spring [@smithKey2020]."
  new_audit(rmd_dir, out, x, list("Beaver dams slow" = "auto"))

  write_intro(rmd_dir, c(
    "Beaver dams slow floods in small valleys each spring and store sediment behind them [@smithKey2020].",
    "", "Beaver dams slow floods [@smithKey2020]."
  ))
  expect_warning(suppressMessages(crd_aud_upd(out, rmd_dir = rmd_dir)),
                 "more than one.*smithKey2020 \\(notes\\)")
})

# --- code-check round 12 -----------------------------------------------------

test_that("an audit whose notes column was deleted still names reviews not carried", {
  rmd_dir <- tempfile("rmd_")
  dir.create(rmd_dir)
  out <- tempfile(fileext = ".csv")
  on.exit(unlink(c(rmd_dir, out), recursive = TRUE))
  y <- "Beaver dams raise water tables in small valleys [@smithKey2020]."
  x <- "Beaver dams slow floods in small valleys each spring [@smithKey2020]."
  new_audit(rmd_dir, out, c(y, "", x), list("Beaver dams slow" = "yes"))
  d <- readr::read_csv(out, show_col_types = FALSE)
  d$notes <- NULL
  readr::write_csv(d, out, na = "")

  write_intro(rmd_dir, "Beaver dams raise water tables in small valleys and slow floods [@smithKey2020].")
  expect_warning(suppressMessages(crd_aud_upd(out, rmd_dir = rmd_dir)),
                 "not carried.*smithKey2020 \\(yes\\)")
})

# --- one row per sentence: carrying a joined row's review (#65) ---------------

s1 <- "Gravel quality declined sharply in the lower reaches of the river [@smithKey2020]."
s2 <- "Fine sediment from forest roads was the main source of that decline [@smithKey2020]."
s3 <- "Ponds also store fine sediment that would otherwise reach spawning beds [@smithKey2020]."
short65 <- "See also [@smithKey2020]."
s1p <- sub("\\.$", "", s1)   # s1's paraphrase when another sentence follows it
s2p <- sub("\\.$", "", s2)

env65 <- function(lines) {
  rmd_dir <- tempfile("rmd_")
  dir.create(rmd_dir)
  write_intro(rmd_dir, lines)
  list(rmd_dir = rmd_dir, out = tempfile(fileext = ".csv"))
}

# The audit an older cred wrote for the chapter in `env`: 0.11 to 0.13 (a row
# per paragraph and key, with claim_group) or, with `lines = TRUE`, before 0.11
# (a row per line and key, without). `fill` sets manual columns, each a value
# or a function of the paraphrase.
old_audit <- function(env, fill = list(), lines = FALSE) {
  raw <- .yaml_strip(crd_chnk_strip(readLines(file.path(env$rmd_dir, "0100-intro.Rmd"))))
  units <- if (lines) as.list(raw[nzchar(trimws(raw))]) else
    lapply(.rmd_paragraphs(raw), `[[`, "text")
  rows <- list()
  for (u in units) {
    keys <- stringr::str_match_all(u, "@([A-Za-z][A-Za-z0-9_:./-]+)")[[1]][, 2L]
    keys <- gsub("[.,:;!?]+$", "", keys)
    for (k in unique(keys[nchar(keys) >= 8L])) {
      rows[[length(rows) + 1L]] <- tibble::tibble(
        section = "intro", citation_key = k, paraphrase = crd_sent_ext_key(u, k)
      )
    }
  }
  d <- dplyr::distinct(dplyr::bind_rows(rows))
  if (!lines) d$claim_group <- .claim_group_ids(d$section, d$paraphrase)
  for (col in c("verified", "notes", "quote", "page_or_section", "claim_type",
                "candidate_quotes", "abstract_check")) {
    v <- fill[[col]]
    d[[col]] <- if (is.null(v)) NA_character_ else if (is.function(v)) v(d$paraphrase) else
      rep_len(v, nrow(d))
  }
  d$row_id <- seq_len(nrow(d))
  readr::write_csv(d, env$out, na = "")
  d
}

# crd_aud_upd() with every warning and message it raised
upd65 <- function(env) {
  w <- character()
  msg <- character()
  res <- withCallingHandlers(
    crd_aud_upd(env$out, rmd_dir = env$rmd_dir),
    warning = function(x) {
      w <<- c(w, conditionMessage(x))
      invokeRestart("muffleWarning")
    },
    message = function(x) {
      msg <<- c(msg, conditionMessage(x))
      invokeRestart("muffleMessage")
    }
  )
  list(res = res, warnings = paste(w, collapse = "\n"), messages = paste(msg, collapse = ""))
}

n_named <- function(u, label) {
  sum(lengths(regmatches(u$warnings, gregexpr(label, u$warnings, fixed = TRUE))))
}

test_that("a joined row's yes goes to each of its sentences, with quote, page, notes and type", {
  env <- env65(paste(s1, s2))
  on.exit(unlink(c(env$rmd_dir, env$out), recursive = TRUE))
  old_audit(env, list(verified = "yes", notes = "checked", quote = "a passage",
                      page_or_section = "p. 12", claim_type = "finding", abstract_check = "ok",
                      candidate_quotes = "[{\"rank\":1}]"))

  u <- upd65(env)

  expect_equal(u$res$paraphrase, c(s1p, s2))
  expect_equal(u$res$verified, c("yes", "yes"))
  expect_equal(u$res$quote, rep("a passage", 2L))
  expect_equal(u$res$page_or_section, rep("p. 12", 2L))
  expect_equal(u$res$notes, rep("checked", 2L))
  expect_equal(u$res$claim_type, rep("finding", 2L))
  expect_true(all(is.na(u$res$candidate_quotes)))
  expect_true(all(is.na(u$res$abstract_check)))
  expect_equal(u$warnings, "")
  expect_match(u$messages, "2 split from rows that held several sentences")
})

test_that("a joined row's no, corrected or context goes to neither sentence, and is named once", {
  for (v in c("no", "corrected", "context")) {
    env <- env65(paste(s1, s2))
    old_audit(env, list(verified = v, notes = "a note", quote = "a passage", page_or_section = "3"))

    u <- upd65(env)

    expect_true(all(is.na(u$res$verified)), info = v)
    expect_true(all(is.na(u$res$quote)), info = v)
    expect_true(all(is.na(u$res$page_or_section)), info = v)
    expect_equal(u$res$notes, rep("a note", 2L), info = v)
    expect_equal(n_named(u, paste0("intro: smithKey2020 (", v, ")")), 1L, info = v)
    unlink(c(env$rmd_dir, env$out), recursive = TRUE)
  }
})

test_that("a joined row's machine verdict is cleared on both sentences, with no warning", {
  for (v in c("auto", "no_match", "abstract_match")) {
    env <- env65(paste(s1, s2))
    old_audit(env, list(verified = v, quote = "a passage", page_or_section = "3",
                        candidate_quotes = "[{\"rank\":1}]", abstract_check = "fail"))

    u <- upd65(env)

    expect_true(all(is.na(u$res$verified)), info = v)
    expect_true(all(is.na(u$res$quote)), info = v)
    expect_true(all(is.na(u$res$page_or_section)), info = v)
    expect_true(all(is.na(u$res$candidate_quotes)), info = v)
    expect_true(all(is.na(u$res$abstract_check)), info = v)
    expect_equal(u$warnings, "", info = v)
    unlink(c(env$rmd_dir, env$out), recursive = TRUE)
  }
})

test_that("a joined row's notes go to each sentence", {
  env <- env65(paste(s1, s2))
  on.exit(unlink(c(env$rmd_dir, env$out), recursive = TRUE))
  old_audit(env, list(notes = "look at table 3"))

  u <- upd65(env)

  expect_equal(u$res$notes, rep("look at table 3", 2L))
  expect_true(all(is.na(u$res$verified)))
  expect_equal(u$warnings, "")
})

test_that("split rows keep co-cited rows in one group, and use no number twice", {
  brackets <- c("[@aaaa2019Key; @bbbb2020Key]", "[@bbbb2020Key; @aaaa2019Key]",
                "[@aaaa2019Key; @bbbb2020Key; @cccc2021Key]")
  for (br in brackets) {
    env <- env65(paste0("Beaver dams raise water tables in small valleys ", br,
                        ". Sediment settles behind them over several seasons [@aaaa2019Key]."))
    d <- old_audit(env, list(verified = "yes"))

    res <- upd65(env)$res

    first <- startsWith(res$paraphrase, "Beaver")
    expect_length(unique(res$claim_group[first]), 1L)
    expect_false(any(res$claim_group[!first] %in% res$claim_group[first]), info = br)
    expect_equal(length(unique(res$claim_group)), length(unique(res$paraphrase)), info = br)
    expect_true(all(res$claim_group %in% d$claim_group | res$claim_group > max(d$claim_group)),
                info = br)
    unlink(c(env$rmd_dir, env$out), recursive = TRUE)
  }
})

test_that("an older audit's joined line row, reviewed no, goes to neither sentence", {
  env <- env65(paste(s1, s2))
  on.exit(unlink(c(env$rmd_dir, env$out), recursive = TRUE))
  old_audit(env, list(verified = "no", notes = "wrong"), lines = TRUE)

  u <- upd65(env)

  expect_true(all(is.na(u$res$verified)))
  expect_equal(u$res$notes, rep("wrong", 2L))
  expect_equal(n_named(u, "intro: smithKey2020 (no)"), 1L)
})

test_that("an older audit's line holding two sentences splits; a third sentence keeps its own line's review", {
  for (v in c("yes", "no")) {
    env <- env65(c(paste(s1, s2), s3))
    old_audit(env, list(verified = function(p) ifelse(p == s3, "corrected", v)), lines = TRUE)

    res <- upd65(env)$res

    expect_equal(res$paraphrase, c(s1p, s2p, s3))
    expect_equal(res$verified[1:2], if (v == "yes") c("yes", "yes") else rep(NA_character_, 2L), info = v)
    expect_equal(res$verified[3], "corrected", info = v)
    unlink(c(env$rmd_dir, env$out), recursive = TRUE)
  }
})

l8 <- c(
  "Gravel quality declined sharply in the lower reaches [@smithKey2020], and fine",
  "sediment from roads was the main source [@smithKey2020]. Beaver dams store sediment behind them in most years [@smithKey2020]."
)

test_that("a sentence judged in two pieces, one shared with another sentence, takes notes only", {
  for (v2 in c("yes", "no")) {
    env <- env65(l8)
    old_audit(env, list(
      verified = function(p) ifelse(p == l8[1], "no", v2),
      notes = function(p) ifelse(p == l8[1], "note one", "note two")
    ), lines = TRUE)

    u <- upd65(env)

    first <- startsWith(u$res$paraphrase, "Gravel")
    expect_true(is.na(u$res$verified[first]), info = v2)
    expect_match(u$res$notes[first], "note one", fixed = TRUE)
    expect_match(u$res$notes[first], "note two", fixed = TRUE)
    expect_match(u$warnings, "smithKey2020 (no)", fixed = TRUE)
    if (v2 == "yes") expect_match(u$warnings, "smithKey2020 (yes)", fixed = TRUE)
    expect_equal(u$res$verified[startsWith(u$res$paraphrase, "Beaver")],
                 if (v2 == "yes") "yes" else NA_character_, info = v2)
    unlink(c(env$rmd_dir, env$out), recursive = TRUE)
  }
})

test_that("a sentence whose shared line was edited takes no verdict from its own line", {
  env <- env65(l8)
  on.exit(unlink(c(env$rmd_dir, env$out), recursive = TRUE))
  old_audit(env, list(verified = "yes"), lines = TRUE)
  write_intro(env$rmd_dir, c(l8[1], sub("from roads", "from logging roads", l8[2])))

  u <- upd65(env)

  expect_true(is.na(u$res$verified[startsWith(u$res$paraphrase, "Gravel")]))
  expect_match(u$warnings, "smithKey2020 (yes)", fixed = TRUE)
})

test_that("a sentence whose line now holds a second citing sentence keeps its review", {
  # Found on a real audit: the old row held the sentence alone; a sentence
  # citing the key since joined it on its line, so the line's old text is gone
  env <- env65(s1)
  on.exit(unlink(c(env$rmd_dir, env$out), recursive = TRUE))
  old_audit(env, list(verified = "corrected", notes = "fixed the figure"), lines = TRUE)
  write_intro(env$rmd_dir, paste(s1, s2))

  u <- upd65(env)

  expect_equal(u$res$paraphrase, c(s1p, s2))
  expect_equal(u$res$verified, c("corrected", NA))
  expect_equal(u$res$notes, c("fixed the figure", NA))
  expect_equal(u$warnings, "")
})

test_that("a sentence two old rows hold, reviewed differently, takes neither verdict", {
  env <- env65(c(paste(s1, s2), "", paste(s1, s3)))
  on.exit(unlink(c(env$rmd_dir, env$out), recursive = TRUE))
  old_audit(env, list(verified = function(p) ifelse(grepl("Fine sediment", p), "yes", "no")))

  res <- upd65(env)$res

  expect_equal(res$paraphrase, c(s1p, s2, s3))
  expect_equal(res$verified, c(NA, "yes", NA))
})

test_that("a sentence left alone when its sibling stops citing the key takes nothing from the joined row", {
  for (v in c("yes", "no")) {
    env <- env65(paste(s1, s2))
    old_audit(env, list(verified = v))
    write_intro(env$rmd_dir, paste(s1, sub(" \\[@smithKey2020\\]", "", s2)))

    u <- upd65(env)

    expect_equal(nrow(u$res), 1L)
    expect_true(is.na(u$res$verified), info = v)
    expect_match(u$warnings, paste0("smithKey2020 (", v, ")"), fixed = TRUE)
    unlink(c(env$rmd_dir, env$out), recursive = TRUE)
  }
})

test_that("the similarity match counts the sentence's own citations of the key", {
  # A sentence falling back to its paragraph does not take the joined row's no
  env <- env65(paste(s1, short65))
  old_audit(env, list(verified = "no"))
  write_intro(env$rmd_dir, paste(sub("sharply", "steeply", s1), short65))
  u <- upd65(env)
  expect_true(all(is.na(u$res$verified)))
  expect_match(u$warnings, "smithKey2020 (no)", fixed = TRUE)
  unlink(c(env$rmd_dir, env$out), recursive = TRUE)

  # A sentence that gains a second citation contests the row with its sibling
  env <- env65(paste(s1, s2))
  old_audit(env, list(verified = "no"))
  write_intro(env$rmd_dir, paste(
    "Gravel quality declined sharply in the lower reaches of the river [@smithKey2020] and its tributaries [@smithKey2020].",
    s2
  ))
  u <- upd65(env)
  expect_true(all(is.na(u$res$verified)))
  expect_match(u$warnings, "smithKey2020 (no)", fixed = TRUE)
  unlink(c(env$rmd_dir, env$out), recursive = TRUE)
})

test_that("an edited sentence takes its own row, not its list item's paragraph row", {
  # Code-check round 1: the item's first sentence falls back to the paragraph,
  # whose row holds the second sentence too and outscored that sentence's own
  item <- function(b) paste("-", s1, b)
  env <- env65(item(s2))
  on.exit(unlink(c(env$rmd_dir, env$out), recursive = TRUE))
  suppressMessages(crd_aud_write(env$rmd_dir, out_file = env$out))
  d <- readr::read_csv(env$out, show_col_types = FALSE)
  d$verified <- c("no", "yes")
  d$notes <- c("item note", "sentence note")
  readr::write_csv(d, env$out, na = "")
  write_intro(env$rmd_dir, item(sub("forest roads", "forest and mining roads", s2)))

  u <- upd65(env)

  expect_equal(u$res$verified[2], "yes")
  expect_equal(u$res$notes[2], "sentence note")
  expect_no_match(u$warnings, "(yes)", fixed = TRUE)
  # The item's own review: its paragraph cites the key twice, so it is named
  expect_true(is.na(u$res$verified[1]))
  expect_match(u$warnings, "smithKey2020 (no)", fixed = TRUE)
})

test_that("an edited sentence whose old row held another sentence takes no third row's review", {
  # Code-check round 2: falling through from the joined row to the next-best
  # row handed the edited sentence another claim's review
  cc <- "Fine sediment from forest roads was a minor source in the upper basin [@smithKey2020]."
  env <- env65(c(paste(s1, s2), "", cc))
  on.exit(unlink(c(env$rmd_dir, env$out), recursive = TRUE))
  old_audit(env, list(verified = function(p) ifelse(p == cc, "no", "yes"),
                      notes = function(p) ifelse(p == cc, "c note", "j note")))
  # The third sentence is deleted, and one word added to the second
  write_intro(env$rmd_dir, paste(s1, sub("forest roads", "forest and mining roads", s2)))

  u <- upd65(env)

  expect_false(any(u$res$verified %in% "no"))
  expect_false(any(grepl("c note", u$res$notes, fixed = TRUE)))
  expect_match(u$warnings, "smithKey2020 (yes)", fixed = TRUE)
})

test_that("a sentence that cited the key twice takes no deleted sentence's review", {
  twice <- "Gravel quality declined sharply in the lower reaches [@smithKey2020] and its tributaries [@smithKey2020]."
  dd <- "Gravel quality declined in the upper reaches over the decade [@smithKey2020]."
  env <- env65(c(twice, "", dd))
  on.exit(unlink(c(env$rmd_dir, env$out), recursive = TRUE))
  suppressMessages(crd_aud_write(env$rmd_dir, out_file = env$out))
  d <- readr::read_csv(env$out, show_col_types = FALSE)
  d$verified <- c("yes", "no")
  readr::write_csv(d, env$out, na = "")
  write_intro(env$rmd_dir, sub(" \\[@smithKey2020\\] and", " and", twice))

  u <- upd65(env)

  expect_true(is.na(u$res$verified))
  expect_match(u$warnings, "smithKey2020 (yes)", fixed = TRUE)
})

test_that("crd_aud_upd(min_similarity = 0) copes with a sentence whose only old row is wider", {
  env <- env65(paste(s1, s2))
  on.exit(unlink(c(env$rmd_dir, env$out), recursive = TRUE))
  d <- old_audit(env, list(verified = "no"))
  # A row whose paraphrase was blanked by hand, as a candidate too
  d <- rbind(d, transform(d[1, ], paraphrase = NA_character_, verified = "yes", row_id = 2L))
  readr::write_csv(d, env$out, na = "")
  write_intro(env$rmd_dir, paste(s1, sub(" \\[@smithKey2020\\]", "", s2)))

  res <- suppressWarnings(suppressMessages(
    crd_aud_upd(env$out, rmd_dir = env$rmd_dir, min_similarity = 0)
  ))

  expect_true(is.na(res$verified))
})

# Code-check round 3: a sentence falling back to its paragraph wanted nothing,
# so nothing contested its old row and a sibling took it
s2twice <- sub("decline", "decline [@smithKey2020] in the lower basin", s2)

test_that("a sibling gaining a citation takes its own row, not its list item's", {
  env <- env65(paste("-", s1, s2))
  on.exit(unlink(c(env$rmd_dir, env$out), recursive = TRUE))
  suppressMessages(crd_aud_write(env$rmd_dir, out_file = env$out))
  d <- readr::read_csv(env$out, show_col_types = FALSE)
  d$verified <- c("no", "yes")
  d$notes <- c("item note", "sentence note")
  readr::write_csv(d, env$out, na = "")
  write_intro(env$rmd_dir, paste("-", s1, s2twice))

  u <- upd65(env)

  expect_equal(u$res$verified[2], "yes")
  expect_equal(u$res$notes[2], "sentence note")
  expect_true(is.na(u$res$verified[1]))
  expect_match(u$warnings, "smithKey2020 (no)", fixed = TRUE)
})

test_that("a sentence added to a list item does not take the item's review", {
  env <- env65(paste("-", s1))
  on.exit(unlink(c(env$rmd_dir, env$out), recursive = TRUE))
  suppressMessages(crd_aud_write(env$rmd_dir, out_file = env$out))
  d <- readr::read_csv(env$out, show_col_types = FALSE)
  d$verified <- "no"
  d$notes <- "item note"
  readr::write_csv(d, env$out, na = "")
  added <- "Gravel quality declined sharply in the upper reaches of the river too [@smithKey2020]."
  write_intro(env$rmd_dir, paste("-", s1, added))

  u <- upd65(env)

  expect_false(any(u$res$verified %in% "no"))
  expect_false(any(grepl("item note", u$res$notes, fixed = TRUE)))
  expect_match(u$warnings, "smithKey2020 (no)", fixed = TRUE)
})

test_that("a sentence gaining a citation beside a short sibling takes no joined row's no", {
  env <- env65(paste(s1, short65))
  on.exit(unlink(c(env$rmd_dir, env$out), recursive = TRUE))
  old_audit(env, list(verified = "no", notes = "joined note"))
  write_intro(env$rmd_dir, paste(
    "Gravel quality declined sharply in the lower reaches of the river [@smithKey2020] and its tributaries [@smithKey2020].",
    short65
  ))

  u <- upd65(env)

  expect_false(any(u$res$verified %in% "no"))
  expect_match(u$warnings, "smithKey2020 (no)", fixed = TRUE)
})

# Code-check round 4: a paragraph row whose one citing sentence is too short
# cites the key once, so nothing marked it wider, and a sibling resembling its
# other text took its review
ponds <- "Ponds also store fine sediment that would otherwise reach spawning beds"

test_that("a sentence newly citing the key takes no short sibling's paragraph row", {
  for (short_new in c("See [@smithKey2020; @jonesKey2019].", "See also [@smithKey2020].")) {
    env <- env65(paste0(ponds, ". See [@smithKey2020]."))
    suppressMessages(crd_aud_write(env$rmd_dir, out_file = env$out))
    d <- readr::read_csv(env$out, show_col_types = FALSE)
    d$verified <- "no"
    d$notes <- "para note"
    readr::write_csv(d, env$out, na = "")
    write_intro(env$rmd_dir, paste0(ponds, " [@smithKey2020]. ", short_new))

    u <- upd65(env)

    k <- u$res$citation_key == "smithKey2020"
    expect_false(any(u$res$verified[k] %in% "no"), info = short_new)
    expect_false(any(grepl("para note", u$res$notes[k], fixed = TRUE)), info = short_new)
    expect_match(u$warnings, "smithKey2020 (no)", fixed = TRUE, info = short_new)
    unlink(c(env$rmd_dir, env$out), recursive = TRUE)
  }
})

test_that("a list item's reworded first sentence and its newly citing second take neither the item's row", {
  env <- env65(paste("-", s1, sub(" \\[@smithKey2020\\]", "", s2)))
  on.exit(unlink(c(env$rmd_dir, env$out), recursive = TRUE))
  suppressMessages(crd_aud_write(env$rmd_dir, out_file = env$out))
  d <- readr::read_csv(env$out, show_col_types = FALSE)
  d$verified <- "no"
  readr::write_csv(d, env$out, na = "")
  write_intro(env$rmd_dir, paste("-", sub("sharply", "steeply", s1), s2))

  u <- upd65(env)

  # The first sentence falls back to an item whose other sentence now cites
  # the key, so it takes nothing by similarity, and the review is named
  expect_true(all(is.na(u$res$verified)))
  expect_match(u$warnings, "smithKey2020 (no)", fixed = TRUE)
})

test_that("an edited sentence fitting two old rows equally takes neither, whatever their order", {
  own <- "Alder thickets shade narrow streams in hot weather [@smithKey2020]."
  neigh <- "Willow cover helps creeks stay cool during warm months [@smithKey2020]."
  for (ord in list(c(own, neigh), c(neigh, own))) {
    env <- env65("Alder thickets shade narrow creeks during warm months [@smithKey2020].")
    readr::write_csv(data.frame(
      section = "intro", claim_group = 1:2, citation_key = "smithKey2020",
      verified = ifelse(ord == own, "yes", "no"), notes = NA, paraphrase = ord, quote = NA,
      claim_type = NA, page_or_section = NA, row_id = 1:2
    ), env$out, na = "")

    u <- upd65(env)

    expect_true(is.na(u$res$verified), info = ord[1])
    expect_match(u$warnings, "smithKey2020 (yes)", fixed = TRUE, info = ord[1])
    unlink(c(env$rmd_dir, env$out), recursive = TRUE)
  }
})

# Code-check round 5: scoring a sentence too short to stand alone by its own
# few words made one shared word decide, and a word-less sibling never
# contested

test_that("a short new sentence takes no deleted sentence's review", {
  gone <- "Coho rearing habitat declined sharply after the 2015 flood [@smithKey2020]."
  env <- env65(c(gone, "", s1))
  on.exit(unlink(c(env$rmd_dir, env$out), recursive = TRUE))
  suppressMessages(crd_aud_write(env$rmd_dir, out_file = env$out))
  d <- readr::read_csv(env$out, show_col_types = FALSE)
  d$verified <- c("no", "yes")
  d$notes <- c("gone note", NA)
  readr::write_csv(d, env$out, na = "")
  write_intro(env$rmd_dir, c(s1, "",
    "Spawning gravel in the upper basin is mostly intact and well sorted. Habitat maps are in [@smithKey2020]."))

  res <- upd65(env)$res

  expect_false(any(res$verified %in% "no"))
  expect_false(any(grepl("gone note", res$notes, fixed = TRUE)))
})

test_that("a short claim rewritten as a full sentence has its paragraph row's review named", {
  env <- env65(paste0(ponds, ". See Smith [@smithKey2020]."))
  on.exit(unlink(c(env$rmd_dir, env$out), recursive = TRUE))
  suppressMessages(crd_aud_write(env$rmd_dir, out_file = env$out))
  d <- readr::read_csv(env$out, show_col_types = FALSE)
  d$verified <- "no"
  d$notes <- "para note"
  readr::write_csv(d, env$out, na = "")
  write_intro(env$rmd_dir, paste0(ponds, ". See Smith on how ponds store fine sediment [@smithKey2020]."))

  u <- upd65(env)

  # The claim was `See Smith`; the sentence now claims more, so the review is
  # not carried, but it is not dropped either: it is named
  expect_true(is.na(u$res$verified))
  expect_match(u$warnings, "smithKey2020 (no)", fixed = TRUE)
})

test_that("a word-less sibling still contests the joined row it is part of", {
  see <- "See [@smithKey2020]."
  env <- env65(paste(s1, see))
  on.exit(unlink(c(env$rmd_dir, env$out), recursive = TRUE))
  old_audit(env, list(verified = "no", notes = "joined note"))
  write_intro(env$rmd_dir, paste(
    "Gravel quality declined sharply [@smithKey2020] in the lower reaches of the river [@smithKey2020].",
    see
  ))

  u <- upd65(env)

  expect_false(any(u$res$verified %in% "no"))
  expect_match(u$warnings, "smithKey2020 (no)", fixed = TRUE)
})

test_that("a sentence that stopped citing the key does not hand its row to its short sibling", {
  env <- env65(paste(short65, s2))
  on.exit(unlink(c(env$rmd_dir, env$out), recursive = TRUE))
  suppressMessages(crd_aud_write(env$rmd_dir, out_file = env$out))
  d <- readr::read_csv(env$out, show_col_types = FALSE)
  d$verified <- c("context", "no")
  d$notes <- c("short note", "long note")
  readr::write_csv(d, env$out, na = "")
  write_intro(env$rmd_dir, paste(short65, sub(" \\[@smithKey2020\\]", "", s2)))

  u <- upd65(env)

  expect_false(any(u$res$verified %in% "no"))
  expect_false(any(grepl("long note", u$res$notes, fixed = TRUE)))
  # The short sentence's old row held the paragraph, so its review is named;
  # the other sentence no longer cites the key, so its claim is gone
  expect_match(u$warnings, "smithKey2020 (context)", fixed = TRUE)
})

# Code-check round 6, and the owner's decision it led to: only single claims
# are matched by similarity, and any other unplaced review is named
k6 <- "Gravel quality declined sharply in the lower reaches of the river [@smithKey2020]."

test_that("a short sentence lengthened beside a citing sibling has its paragraph row named", {
  env <- env65(paste(k6, "See Smith [@smithKey2020]."))
  on.exit(unlink(c(env$rmd_dir, env$out), recursive = TRUE))
  suppressMessages(crd_aud_write(env$rmd_dir, out_file = env$out))
  d <- readr::read_csv(env$out, show_col_types = FALSE)
  d$verified <- c("yes", "no")
  d$notes <- c(NA, "para note")
  readr::write_csv(d, env$out, na = "")
  write_intro(env$rmd_dir, paste(k6, "See Smith on how ponds store fine sediment [@smithKey2020]."))

  u <- upd65(env)

  expect_equal(u$res$verified, c("yes", NA))
  expect_match(u$warnings, "smithKey2020 (no)", fixed = TRUE)
})

test_that("a sentence that stops citing hands no review to a sibling grown short", {
  env <- env65(paste("See also the road surveys of the upper basin by Smith [@smithKey2020].", s2))
  on.exit(unlink(c(env$rmd_dir, env$out), recursive = TRUE))
  suppressMessages(crd_aud_write(env$rmd_dir, out_file = env$out))
  d <- readr::read_csv(env$out, show_col_types = FALSE)
  d$verified <- c("context", "no")
  d$notes <- c("survey note", "fine note")
  readr::write_csv(d, env$out, na = "")
  write_intro(env$rmd_dir, paste(short65, sub(" \\[@smithKey2020\\]", "", s2)))

  u <- upd65(env)

  expect_true(is.na(u$res$verified))
  expect_false(any(grepl("fine note", u$res$notes, fixed = TRUE)))
  expect_match(u$warnings, "smithKey2020 (context)", fixed = TRUE)
})

test_that("an audit this branch wrote updates to the same bytes, and an edited sentence keeps its review", {
  env <- env65(c(paste(s1, s2), "", "Beaver dams raise water tables in small valleys [@jonesKey2019]."))
  on.exit(unlink(c(env$rmd_dir, env$out), recursive = TRUE))
  suppressMessages(crd_aud_write(env$rmd_dir, out_file = env$out))
  d <- readr::read_csv(env$out, show_col_types = FALSE)
  d$verified <- c("yes", "no", NA)
  d$notes <- c("n1", "n2", NA)
  readr::write_csv(d, env$out, na = "")

  expect_equal(upd65(env)$warnings, "")
  first <- readBin(env$out, "raw", file.size(env$out))
  u2 <- upd65(env)
  expect_equal(u2$warnings, "")
  expect_identical(readBin(env$out, "raw", file.size(env$out)), first)

  write_intro(env$rmd_dir, c(paste(sub("sharply", "steeply", s1), s2), "",
                             "Beaver dams raise water tables in small valleys [@jonesKey2019]."))
  res <- upd65(env)$res
  expect_equal(res$verified[startsWith(res$paraphrase, "Gravel")], "yes")
  expect_equal(res$verified[startsWith(res$paraphrase, "Fine")], "no")
  expect_equal(res$notes[startsWith(res$paraphrase, "Fine")], "n2")
})

test_that("a sentence falling back to its paragraph takes only the joined row's notes", {
  env <- env65(paste(s1, short65))
  on.exit(unlink(c(env$rmd_dir, env$out), recursive = TRUE))
  old_audit(env, list(verified = "yes", notes = "checked", quote = "a passage"))

  u <- upd65(env)

  expect_equal(u$res$verified, c("yes", NA))
  expect_equal(u$res$quote, c("a passage", NA))
  expect_equal(u$res$notes, c("checked", "checked"))
  expect_equal(u$res$paraphrase[2], paste(s1, short65))
  expect_match(u$warnings, "smithKey2020 (yes)", fixed = TRUE)
})

test_that("a list item's first sentence keeps its review; its sibling takes a yes and the notes", {
  item <- paste("-", s1, s2)
  for (v in c("yes", "no")) {
    env <- env65(item)
    old_audit(env, list(verified = v, notes = "n", quote = "a passage", page_or_section = "3"))

    u <- upd65(env)

    expect_equal(u$res$paraphrase[1], item)
    expect_equal(u$res$verified, c(v, if (v == "yes") "yes" else NA), info = v)
    expect_equal(u$res$quote, c("a passage", if (v == "yes") "a passage" else NA), info = v)
    expect_equal(u$res$notes, c("n", "n"), info = v)
    expect_equal(u$warnings, "", info = v)
    unlink(c(env$rmd_dir, env$out), recursive = TRUE)
  }
})

test_that("an older audit keeps a list item's machine verdict on its first sentence", {
  env <- env65(paste("-", s1, s2))
  on.exit(unlink(c(env$rmd_dir, env$out), recursive = TRUE))
  old_audit(env, list(verified = "auto", quote = "a passage"), lines = TRUE)

  res <- upd65(env)$res

  expect_equal(res$verified, c("auto", NA))
  expect_equal(res$quote, c("a passage", NA))
})

test_that("a sentence added between two keeps their reviews, and is unreviewed", {
  env <- env65(paste(s1, s2))
  on.exit(unlink(c(env$rmd_dir, env$out), recursive = TRUE))
  suppressMessages(crd_aud_write(env$rmd_dir, out_file = env$out))
  d <- readr::read_csv(env$out, show_col_types = FALSE)
  d$verified <- c("yes", "no")
  readr::write_csv(d, env$out, na = "")
  added <- "Beaver ponds were counted along every surveyed tributary each autumn [@smithKey2020]."
  write_intro(env$rmd_dir, paste(s1, added, s2))

  u <- upd65(env)

  expect_equal(u$res$paraphrase, c(s1p, sub("\\.$", "", added), s2))
  expect_equal(u$res$verified, c("yes", NA, "no"))
  expect_equal(u$warnings, "")
})

test_that("crd_aud_upd writes no hidden column", {
  env <- env65(paste(s1, s2))
  on.exit(unlink(c(env$rmd_dir, env$out), recursive = TRUE))
  suppressMessages(crd_aud_write(env$rmd_dir, out_file = env$out))
  before <- names(readr::read_csv(env$out, show_col_types = FALSE))

  upd65(env)

  after <- names(readr::read_csv(env$out, show_col_types = FALSE))
  expect_setequal(after, union(before, c("candidate_quotes", "abstract_check")))
})

# Every verdict, by audit age, Rmd layout and edit, for a key cited in two
# sentences of a paragraph, beside a control paragraph citing another key once
test_that("no review lands on text its reviewer did not see, and every one is placed or named", {
  ctrl <- "Beaver dams raise water tables in small valleys [@jonesKey2019]."
  layouts <- list(
    one = function(a, b) c(paste(a, b), "", ctrl),
    wrapped = function(a, b) {
      w <- strwrap(paste(a, b), width = 60)
      c(w, "", ctrl)
    }
  )
  edits <- list(
    none  = function(a, b) list(a, b),
    other = function(a, b) list(a, sub("forest", "logging", b)),
    this  = function(a, b) list(sub("sharply", "steeply", a), b)
  )
  verdicts <- c("yes", "no", "corrected", "context", "auto", "no_match", "abstract_match", NA)
  human <- c("yes", "no", "corrected", "context")
  norm <- function(x) gsub("\\s+", " ", sub("\\.$", "", trimws(x)))
  n <- 0L
  for (v in verdicts) for (age in c("lines", "groups")) for (lay in names(layouts)) {
    for (ed in names(edits)) {
      info <- paste(v, age, lay, ed)
      env <- env65(layouts[[lay]](s1, s2))
      old <- old_audit(env, list(verified = v, notes = function(p) paste0("note ", seq_along(p))),
                       lines = age == "lines")
      e <- edits[[ed]](s1, s2)
      write_intro(env$rmd_dir, layouts[[lay]](e[[1]], e[[2]]))

      u <- upd65(env)
      res <- u$res
      k <- res$citation_key == "smithKey2020"
      ok <- old[old$citation_key == "smithKey2020", ]

      # The control row is untouched
      ctl <- res[res$citation_key == "jonesKey2019", ]
      expect_identical(as.character(ctl$verified), as.character(v), info = info)
      expect_equal(ctl$notes, old$notes[old$citation_key == "jonesKey2019"], info = info)
      # The texts the extractor before 0.11.0 wrote for each sentence's lines
      scan <- .cit_ext_rmd(file.path(env$rmd_dir, "0100-intro.Rmd"))

      for (r in which(k & !is.na(res$verified))) {
        # A verdict comes from an old row the sentence resembles ...
        src <- ok[!is.na(ok$verified) & ok$verified == res$verified[r], ]
        own_lines <- unlist(scan$legacy_paraphrase[scan$paraphrase == res$paraphrase[r] &
                                                     scan$citation_key == "smithKey2020"])
        seen <- vapply(src$paraphrase, function(p) {
          p %in% own_lines ||
            grepl(norm(res$paraphrase[r]), norm(p), fixed = TRUE) ||
            grepl(norm(p), norm(res$paraphrase[r]), fixed = TRUE) ||
            .token_score(p, .paraphrase_tokens(res$paraphrase[r])) >= 0.4
        }, logical(1L))
        expect_true(any(seen), info = info)
        # ... and only a yes from one that held another sentence citing the key
        if (res$verified[r] != "yes") {
          expect_true(any(seen & .sent_cites(src$paraphrase, "smithKey2020") <= 1L), info = info)
        }
      }
      # Every review is placed or named
      for (j in seq_len(nrow(ok))) {
        if (!is.na(ok$verified[j]) && ok$verified[j] %in% human &&
              !ok$verified[j] %in% res$verified[k]) {
          expect_match(u$warnings, paste0("smithKey2020 (", ok$verified[j], ")"), fixed = TRUE,
                       info = info)
        }
        if (!any(grepl(ok$notes[j], res$notes[k], fixed = TRUE))) {
          expect_match(u$warnings, "smithKey2020 (", fixed = TRUE, info = info)
        }
      }
      n <- n + 1L
      unlink(c(env$rmd_dir, env$out), recursive = TRUE)
    }
  }
  expect_equal(n, 96L)
})

# Code-check rounds 1 to 4 each found the similarity match taking, or failing
# to take, a row by resemblance alone, when old rows hold one sentence, a
# joined pair, or a paragraph holding sentences that do or do not cite the key.
# Every composition of old rows an edited sentence can be scored against, each
# kind with its own note, so the note a row ends with says which old row it
# came from: the edited sentence alone, as a list item's second sentence beside
# a first sentence falling back to the item (as written, and edited), and
# citing the key twice; each set in both orders, since a tie once went to the
# earlier row.
test_that("the similarity match takes a sentence's own row, and no other claim's", {
  own_old <- s2
  sib <- s1p
  kinds <- list(
    OWN        = list(text = own_old, v = "yes"),
    WIDE_HOLD  = list(text = paste0("- ", sib, ". ", own_old), v = "corrected"),
    WIDE_OTHER = list(text = paste(sib, own_old), v = "context"),
    NEIGH      = list(text = "Fine sediment from forest roads was a minor source in the upper basin [@smithKey2020].",
                      v = "no"),
    TWICE      = list(text = sub("decline", "decline [@smithKey2020] and its tributaries", own_old),
                      v = "corrected"),
    # a paragraph whose one citing sentence is too short: it held this
    # sentence's words without citing the key in it
    FELL_OTHER = list(text = paste(sub(" \\[@smithKey2020\\]", "", own_old), "See [@smithKey2020]."),
                      v = "no")
  )
  new_one <- sub("forest roads", "forest and mining roads", own_old)
  new_two <- sub("decline", "decline [@smithKey2020] and its tributaries", new_one)
  layouts <- list(alone = new_one, item = paste0("- ", sib, ". ", new_one),
                  item_edit = paste0("- ", sub("sharply", "steeply", sib), ". ", new_one),
                  gains = new_two)
  sets <- list(c("OWN"), c("OWN", "NEIGH"), c("OWN", "WIDE_HOLD"), c("OWN", "WIDE_HOLD", "NEIGH"),
               c("WIDE_OTHER"), c("WIDE_OTHER", "NEIGH"), c("WIDE_HOLD"), c("WIDE_HOLD", "NEIGH"),
               c("TWICE"), c("TWICE", "NEIGH"), c("NEIGH"),
               c("FELL_OTHER"), c("OWN", "FELL_OTHER"), c("FELL_OTHER", "NEIGH"))
  # The kind whose review the edited sentence takes, or NA. Only single
  # claims (OWN, NEIGH) are taken; a row holding more is taken by no one, and
  # beside one that fits as well without holding its text, a single claim is
  # another's (FELL_OTHER held this sentence's words without the citation)
  expected <- function(set, lay) {
    if ("OWN" %in% set && !"FELL_OTHER" %in% set) return("OWN")
    # a lone resembling neighbour is taken, as on main
    if (identical(set, "NEIGH")) "NEIGH" else NA_character_
  }
  n <- 0L
  for (lay in names(layouts)) for (ord in c("fwd", "rev")) for (set0 in sets) {
    set <- if (ord == "rev") rev(set0) else set0
    info <- paste(lay, paste(set, collapse = "+"))
    env <- env65(layouts[[lay]])
    readr::write_csv(data.frame(
      section = "intro", claim_group = seq_along(set), citation_key = "smithKey2020",
      verified = vapply(set, function(x) kinds[[x]]$v, ""), notes = paste("note", set),
      paraphrase = vapply(set, function(x) kinds[[x]]$text, ""), quote = NA, claim_type = NA,
      page_or_section = NA, row_id = seq_along(set)
    ), env$out, na = "")

    u <- upd65(env)

    row <- startsWith(u$res$paraphrase, "Fine sediment")
    ex <- expected(set, lay)
    expect_identical(as.character(u$res$notes[row]), if (is.na(ex)) NA_character_ else paste("note", ex),
                     info = info)
    expect_identical(as.character(u$res$verified[row]), if (is.na(ex)) NA_character_ else kinds[[ex]]$v,
                     info = info)
    # No other row takes any of these reviews
    expect_false(any(grepl("note", u$res$notes[!row], fixed = TRUE)), info = info)
    # Every review not carried is named, unless nothing resembled its row
    for (x in setdiff(set, c(ex, "NEIGH"))) {
      expect_match(u$warnings, paste0("smithKey2020 (", kinds[[x]]$v, ")"), fixed = TRUE, info = info)
    }
    n <- n + 1L
    unlink(c(env$rmd_dir, env$out), recursive = TRUE)
  }
  expect_equal(n, 112L)
})

# Code-check round 5 found the 112 cases above never make the target a
# sentence too short to stand alone, nor keep the sibling of a sentence
# gaining a citation. A short target, in a paragraph that cites the key only
# in it (scored by its paragraph) or in another sentence too (takes nothing),
# against each composition of old rows; and a sentence gaining a citation
# beside a sibling that is still there, long, short or word-less.
test_that("a short sentence takes only its own paragraph row, and a joined row's sibling contests it", {
  ctx <- "Ponds also store fine sediment that would otherwise reach spawning beds"
  t_old <- "See the Smith maps [@smithKey2020]."
  t_new <- "See Smith survey maps [@smithKey2020]."   # under 40 characters, as is t_old
  kinds <- list(
    OWNP   = list(text = paste0(ctx, ". ", t_old), v = "yes"),           # its old paragraph row
    JOINED = list(text = paste0(ctx, " [@smithKey2020] ", t_old), v = "context"),
    NEIGH  = list(text = "Smith counted spawners in every tributary each autumn [@smithKey2020].", v = "no")
  )
  layouts <- list(
    alone = paste0(ctx, ". ", t_new),                    # cites the key only in the short sentence
    shared = paste0(ctx, " [@smithKey2020]. ", t_new)     # cites it in the other sentence too
  )
  sets <- list("OWNP", "JOINED", "NEIGH", c("OWNP", "NEIGH"), c("JOINED", "NEIGH"), c("OWNP", "JOINED"))
  # A short sentence never takes a row by similarity: its few words cannot
  # say which claim it was
  expected <- function(set, lay) NA_character_
  n <- 0L
  for (lay in names(layouts)) for (ord in c("fwd", "rev")) for (set0 in sets) {
    set <- if (ord == "rev") rev(set0) else set0
    info <- paste(lay, paste(set, collapse = "+"))
    env <- env65(layouts[[lay]])
    readr::write_csv(data.frame(
      section = "intro", claim_group = seq_along(set), citation_key = "smithKey2020",
      verified = vapply(set, function(x) kinds[[x]]$v, ""), notes = paste("note", set),
      paraphrase = vapply(set, function(x) kinds[[x]]$text, ""), quote = NA, claim_type = NA,
      page_or_section = NA, row_id = seq_along(set)
    ), env$out, na = "")

    u <- upd65(env)

    ex <- expected(set, lay)
    took <- u$res$notes[grepl("note", u$res$notes, fixed = TRUE)]
    expect_identical(as.character(took), if (is.na(ex)) character() else paste("note", ex), info = info)
    if (!is.na(ex)) {
      expect_equal(u$res$verified[u$res$notes %in% paste("note", ex)], kinds[[ex]]$v, info = info)
    }
    for (x in setdiff(set, c(ex, "NEIGH"))) {
      expect_match(u$warnings, paste0("smithKey2020 (", kinds[[x]]$v, ")"), fixed = TRUE, info = info)
    }
    n <- n + 1L
    unlink(c(env$rmd_dir, env$out), recursive = TRUE)
  }

  # A sentence gaining a citation, its joined row's other sentence still there
  gained <- "Gravel quality declined sharply [@smithKey2020] in the lower reaches of the river [@smithKey2020]."
  for (sib in c(s2, short65, "See [@smithKey2020].")) {
    for (ord in c("fwd", "rev")) {
      env <- env65(paste(s1, sib))
      old_audit(env, list(verified = "no", notes = "joined note"))
      write_intro(env$rmd_dir, if (ord == "fwd") paste(gained, sib) else paste(sib, gained))

      u <- upd65(env)

      expect_false(any(u$res$verified %in% "no"), info = paste(sib, ord))
      expect_match(u$warnings, "smithKey2020 (no)", fixed = TRUE, info = paste(sib, ord))
      n <- n + 1L
      unlink(c(env$rmd_dir, env$out), recursive = TRUE)
    }
  }
  expect_equal(n, 30L)
})

test_that("crd_aud_upd keeps the review of a rendered key beside a commented one (#72)", {
  # The comment's key is masked, not its text deleted, so the rendered key's
  # sentence is the paraphrase an older audit holds and the exact join keeps it.
  rmd_dir <- tempfile("rmd_")
  dir.create(rmd_dir)
  on.exit(unlink(rmd_dir, recursive = TRUE))
  sentence <- paste(
    "Beaver dams raise water tables in small valleys",
    "<!-- check [@smith2020SalmonHabitat] --> [@jones2019BeaverEcology]."
  )
  writeLines(sentence, file.path(rmd_dir, "0100-intro.Rmd"))
  audit_file <- tempfile("audit_", fileext = ".csv")
  on.exit(unlink(audit_file), add = TRUE)
  suppressMessages(crd_aud_write(rmd_dir = rmd_dir, out_file = audit_file))

  # What an audit written before the mask held: a row for each key
  d <- readr::read_csv(audit_file, show_col_types = FALSE)
  expect_equal(d$citation_key, "jones2019BeaverEcology")
  expect_equal(d$paraphrase, sentence)
  d$verified <- "yes"
  d$notes <- "checked"
  old <- d
  old$citation_key <- "smith2020SalmonHabitat"
  old$verified <- NA
  old$notes <- NA
  old$row_id <- max(d$row_id) + 1L
  readr::write_csv(dplyr::bind_rows(d, old), audit_file, na = "")

  res <- suppressMessages(crd_aud_upd(audit_file, rmd_dir = rmd_dir))
  expect_equal(res$citation_key, "jones2019BeaverEcology")
  expect_equal(res$verified, "yes")
  expect_equal(res$notes, "checked")
})

test_that("Quarto chapters order and name by their number, with no warning (#73)", {
  expect_identical(
    expect_no_warning(.chapter_order(c("0100-habitat.qmd", "0200-beaver.Rmd", "x/0050-intro.QMD"))),
    c(100L, 200L, 50L)
  )
  expect_identical(.section_name(c("0100-habitat.qmd", "0200-beaver.Rmd", "0300-fry.rmd")),
                   c("habitat", "beaver", "0300-fry.rmd"))
})

test_that("crd_aud_write audits Quarto chapters in order, without cross-reference rows (#73)", {
  rmd_dir <- tempfile("qmd_")
  dir.create(rmd_dir)
  on.exit(unlink(rmd_dir, recursive = TRUE))
  writeLines(c(
    "# Beaver {#sec-beaver}",
    "",
    "As @fig-dams shows, beaver dams raise summer water tables [@jones2019BeaverEcology]."
  ), file.path(rmd_dir, "0200-beaver.qmd"))
  writeLines(c(
    "# Habitat",
    "",
    "See @sec-beaver. Fry counts fell sharply in every surveyed reach [@smith2020SalmonHabitat]."
  ), file.path(rmd_dir, "0100-habitat.qmd"))
  out <- tempfile(fileext = ".csv")
  on.exit(unlink(out), add = TRUE)
  expect_no_warning(suppressMessages(
    crd_aud_write(rmd_dir = rmd_dir, out_file = out, pattern = "^[0-9]{4}-.*\\.qmd$")
  ))
  res <- readr::read_csv(out, show_col_types = FALSE)
  expect_equal(res$section, c("habitat", "beaver"))
  expect_equal(res$citation_key, c("smith2020SalmonHabitat", "jones2019BeaverEcology"))
})
