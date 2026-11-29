# Tests for where each PDF page starts in a stored document (#56).

# A page of distinct words: page i's words carry its number, so no phrase
# repeats across pages unless a test makes it.
page_text <- function(i, n = 60L, head = NULL) {
  paste(c(head, paste0("w", i, "x", seq_len(n))), collapse = " ")
}

test_that("each page is found where it starts in text read as one document", {
  pages <- vapply(1:5, page_text, character(1))
  doc <- paste(pages, collapse = "\n\n")
  got <- .crd_page_starts(doc, pages)
  want <- as.integer(cumsum(c(1L, nchar(pages[-5]) + 2L)))
  expect_identical(got, want)
})

test_that("a repeated running head does not anchor a page; the words after it do", {
  head <- "Journal of Salmon Habitat Studies Volume Twelve Number Three"
  pages <- vapply(1:4, function(i) page_text(i, head = head), character(1))
  doc <- paste(pages, collapse = "\n")
  got <- .crd_page_starts(doc, pages)
  # The head alone matches every page, so it never anchors one; a window that
  # runs from inside the head into the page's own words does. Each start lies
  # between the page's true start and its first word past the head.
  true_at <- as.integer(cumsum(c(1L, nchar(pages[-4]) + 1L)))
  body_at <- c(1L, vapply(2:4, function(i) regexpr(paste0("w", i, "x1 "), doc, fixed = TRUE)[1], 1L))
  expect_false(anyNA(got))
  expect_true(all(got >= true_at & got <= body_at))
  expect_true(all(got[-1] > true_at[-1]))
})

test_that("a page located past its running head puts the head's words on the page before", {
  # The head repeats, so page 2's start is located inside it: its first words
  # read as page 1. This is the documented limit of a located start.
  head <- "Journal of Salmon Habitat Studies Volume Twelve Number Three"
  pages <- vapply(1:3, function(i) page_text(i, head = head), character(1))
  doc <- paste(pages, collapse = "\n")
  st <- .crd_page_starts(doc, pages)
  true2 <- nchar(pages[1]) + 2L
  expect_gt(st[2], true2)
  r <- .crd_page_range(st, start = true2, end = true2 + 5L)
  expect_identical(r$page, 1L)
  # Past the located start, the page is page 2 again.
  expect_identical(.crd_page_range(st, start = st[2], end = st[2] + 5L)$page, 2L)
})

test_that("a page whose words begin past the lead, or never appear, is NA", {
  pages <- vapply(1:4, page_text, character(1))
  doc <- paste(pages[-3], collapse = "\n\n")   # page 3's text never reached the document
  got <- .crd_page_starts(doc, pages)
  expect_true(is.na(got[3]))
  expect_false(anyNA(got[1:2]))
  # Page 4 cannot be checked against page 3's end, which the document lacks.
  expect_true(is.na(got[4]))
  # 40 words of a page's own, all repeated elsewhere, then its body: past a lead of 30.
  filler <- paste(rep("same words again", 14), collapse = " ")
  pages2 <- c(page_text(1), paste(filler, page_text(2)))
  doc2 <- paste(c(pages2[1], filler, pages2[2]), collapse = "\n")
  expect_true(is.na(.crd_page_starts(doc2, pages2)[2]))
})

test_that("a two-column page is never placed a column late: its start is NA, its range widens", {
  # pdftools prints a two-column page line by line, left and right side by
  # side; the stored text holds the left column, then the right. With left
  # lines shorter than a window, every early window crosses the gutter.
  col_page <- function(i, lines = 30L) {
    left <- vapply(seq_len(lines), function(j) paste0("l", i, "x", j, "y", 1:6, collapse = " "), "")
    right <- vapply(seq_len(lines), function(j) paste0("r", i, "x", j, "y", 1:9, collapse = " "), "")
    list(pdftools = paste(paste(left, right, sep = "    "), collapse = "\n"),
         stored = paste(c(left, right), collapse = "\n"))
  }
  pg <- lapply(1:4, col_page)
  pages <- vapply(pg, `[[`, "", "pdftools")
  stored <- vapply(pg, `[[`, "", "stored")
  doc <- paste(stored, collapse = "\n\n")
  true_at <- as.integer(cumsum(c(1L, nchar(stored[-4]) + 2L)))
  got <- .crd_page_starts(doc, pages)
  # A start is either right or not given: never late.
  expect_true(all(is.na(got) | got <= true_at + 200L))
  r <- .crd_page_range(got, start = true_at[2] + 10L, end = true_at[2] + 50L)
  expect_true(r$page <= 2L && r$page_end >= 2L)
})

test_that("a page too short to anchor, such as a figure, does not cost the next its start", {
  pages <- c(page_text(1), "Figure 3", page_text(3))
  doc <- paste(pages, collapse = "\n\n")
  got <- .crd_page_starts(doc, pages)
  expect_true(is.na(got[2]))
  expect_identical(got[3], as.integer(nchar(pages[1]) + nchar(pages[2]) + 5L))
})

test_that("a short page whose text the reader dropped allows the next page no extra words", {
  # Page 2 is too short to anchor and its words never reached the document;
  # page 3 is two-column with left lines too short to anchor, so its first
  # unique window sits a column in. Allowing page 2's six words would keep it.
  left <- paste0("l3y", 1:35)
  right <- vapply(1:10, function(j) paste0("r3x", j, "y", 1:9, collapse = " "), "")
  p3_pdftools <- paste(paste(left[1:10], right, sep = "    "), collapse = "\n")
  p3_stored <- paste(c(paste(left, collapse = " "), right), collapse = "\n")
  pages <- c(page_text(1), "one two three four five six", p3_pdftools, page_text(4))
  doc <- paste(c(pages[1], p3_stored, pages[4]), collapse = "\n\n")
  true3 <- nchar(pages[1]) + 3L
  got <- .crd_page_starts(doc, pages)
  expect_true(is.na(got[3]) || got[3] <= true3 + 40L)
  r <- .crd_page_range(got, start = true3 + 5L, end = true3 + 20L)
  expect_true(r$page <= 3L && r$page_end >= 3L)
})

test_that("pages read out of order keep only the increasing run", {
  pages <- vapply(1:5, page_text, character(1))
  # Page 4's text sits before page 2's in the document, as a two-column page can be read.
  doc <- paste(pages[c(1, 4, 2, 3, 5)], collapse = "\n\n")
  got <- .crd_page_starts(doc, pages)
  expect_true(is.na(got[4]))
  # Pages 2 and 5 follow page 4's text and page 3's, not their own previous
  # page's end, so their starts are not vouched for; page 3 follows page 2's.
  expect_true(all(is.na(got[c(2, 5)])))
  expect_false(anyNA(got[c(1, 3)]))
  expect_true(all(diff(got[!is.na(got)]) > 0))
})

test_that("the pdftools text gets exact starts, after normalising as the stored text is", {
  skip_if_not_installed("ragnar", "0.4.0")
  pages <- c("first line  \r\nsecond\t\n", "\fthird page \nend", "last")
  doc <- as.character(ragnar::MarkdownDocument(paste(pages, collapse = "\n\n"), origin = "x"))
  got <- .crd_page_starts(doc, pages, exact = TRUE)
  expect_identical(substring(doc, got[2], got[2] + 9L), "\nthird pag")
  expect_identical(substring(doc, got[3], got[3] + 3L), "last")
})

test_that("a passage's page range comes from the starts around it", {
  starts <- c(1L, 101L, NA, 301L, 401L)
  r <- .crd_page_range(starts, start = c(1L, 150L, 250L, 350L, 50L, 450L),
                       end = c(90L, 160L, 260L, 420L, 120L, 460L))
  expect_identical(r$page, c(1L, 2L, 2L, 4L, 1L, 5L))
  # Page 3 is not located, so text from 101 to 300 may lie on 2 or 3.
  expect_identical(r$page_end, c(1L, 3L, 3L, 5L, 3L, 5L))
  na <- .crd_page_range(integer(), 1L, 2L)
  expect_identical(na, list(page = NA_integer_, page_end = NA_integer_))
})

test_that("the page functions are self-contained, so a mirai worker can run them", {
  f <- .crd_page_starts
  environment(f) <- baseenv()
  pages <- vapply(1:3, page_text, character(1))
  expect_identical(f(paste(pages, collapse = "\n\n"), pages),
                   .crd_page_starts(paste(pages, collapse = "\n\n"), pages))
  expect_false(any(c(".crd_page_range", ".crd_origin_id") %in% all.names(body(.crd_page_starts))))
})

# --- In prepare and the ingest ----------------------------------------------

test_that("prepare writes each page's start to a file of its own, never to the notes", {
  skip_if_not_installed("ragnar", "0.4.0")
  log <- withr::local_tempdir()
  pdf <- system.file("extdata", "storage", "TOYPDF1", "salmon_habitat.pdf", package = "cred")
  nul <- eval(quote(function(path) stop("Embedded NUL in string.")), baseenv())
  prepare <- .crd_ingest_prepare(.crd_test_embed, log, read = nul)
  chunks <- prepare(pdf)
  pg <- .crd_ingest_pages(log)
  n <- length(pdftools::pdf_text(pdf))
  expect_identical(pg$page, seq_len(n))
  expect_identical(unique(pg$origin), pdf)
  # Read with pdftools, so every start is exact: page p's text begins there.
  doc <- as.character(chunks@document)
  norm <- vapply(pdftools::pdf_text(pdf), function(p) as.character(ragnar::MarkdownDocument(p, origin = "p")), "")
  expect_identical(substring(doc, pg$start, pg$start + nchar(norm) - 1L), unname(norm))
  expect_identical(.crd_ingest_notes(log)$kind, "read_pdftools")
})

test_that("prepare locates pages in text the reader gave, and writes none for a file with no pages", {
  skip_if_not_installed("ragnar", "0.4.0")
  log <- withr::local_tempdir()
  path <- file.path(withr::local_tempdir(), "doc.md")
  want <- .crd_test_paged_doc(path, lost = 3L)
  prepare <- .crd_ingest_prepare(.crd_test_embed, log, read = .crd_test_read_text,
                                 pages = .crd_test_pages)
  prepare(path)
  pg <- .crd_ingest_pages(log)
  expect_identical(pg$start[1:2], want[1:2])
  # Page 3's text is not in the document, so neither it nor page 4 is vouched for.
  expect_true(all(is.na(pg$start[3:4])))

  log2 <- withr::local_tempdir()
  # The default reader is pdftools, which cannot read a text file: no pages.
  .crd_ingest_prepare(.crd_test_embed, log2, read = .crd_test_read_text)(path)
  expect_identical(nrow(.crd_ingest_pages(log2)), 0L)
})

test_that("prepare writes pages when the embedding service fails and ragnar embeds later", {
  skip_if_not_installed("ragnar", "0.4.0")
  log <- withr::local_tempdir()
  path <- file.path(withr::local_tempdir(), "doc.md")
  .crd_test_paged_doc(path)
  down <- eval(quote(function(x) stop("Failed to perform HTTP request.")), baseenv())
  chunks <- .crd_ingest_prepare(down, log, read = .crd_test_read_text, pages = .crd_test_pages)(path)
  expect_false("embedding" %in% names(chunks))
  expect_identical(.crd_ingest_pages(log)$page, 1:4)
})
