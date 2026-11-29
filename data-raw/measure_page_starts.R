# data-raw/measure_page_starts.R
#
# How many PDF pages .crd_page_starts() locates in the text a store keeps
# (#56; research/store-pages.md). Samples PDFs from a Zotero storage
# directory, reads each as crd_store_build() does (the markdown reader, or
# pdftools when it fails), and locates each pdftools page in that text.
#
# Prints one row per PDF, by sample index, never by file name: the library is
# the user's own. Run from the package root:
#
#   Rscript data-raw/measure_page_starts.R <zotero storage dir> [n = 25] [seed = 56]

pkgload::load_all(quiet = TRUE)   # the source tree, not an installed cred

args <- commandArgs(trailingOnly = TRUE)
storage <- args[1]
n <- if (length(args) >= 2L) as.integer(args[2]) else 25L
seed <- if (length(args) >= 3L) as.integer(args[3]) else 56L
stopifnot(!is.na(storage), dir.exists(storage))

pdfs <- list.files(storage, pattern = "[.]pdf$", recursive = TRUE, full.names = TRUE)
set.seed(seed)
pdfs <- sample(pdfs)

rows <- list()
for (f in pdfs) {
  if (length(rows) >= n) break
  pages <- tryCatch(pdftools::pdf_text(f), error = function(e) NULL)
  if (length(pages) < 2L || sum(nchar(trimws(pages))) < 2000L) next   # one page, or a scan
  t0 <- Sys.time()
  md <- tryCatch(as.character(ragnar::read_as_markdown(f)), error = function(e) NA_character_)
  exact <- is.na(md) || !nzchar(trimws(md))
  doc <- if (exact) as.character(ragnar::MarkdownDocument(paste(pages, collapse = "\n\n"), origin = f)) else md
  starts <- .crd_page_starts(doc, pages, exact = exact)
  rows[[length(rows) + 1L]] <- data.frame(
    pdf = length(rows) + 1L,
    pages = length(pages),
    reader = if (exact) "pdftools" else "markdown",
    located = sum(!is.na(starts)),
    share = round(mean(!is.na(starts)), 3),
    secs = round(as.numeric(Sys.time() - t0, units = "secs"), 1)
  )
  message(sprintf("%2d/%d: %d pages, %.0f%% located", length(rows), n, length(pages),
                  100 * mean(!is.na(starts))))
}
res <- do.call(rbind, rows)
print(res, row.names = FALSE)
cat("\nPDFs:", nrow(res), "| pages:", sum(res$pages), "| located:", sum(res$located),
    sprintf("(%.1f%%)", 100 * sum(res$located) / sum(res$pages)),
    "| median share (markdown-read):", median(res$share[res$reader == "markdown"]), "\n")
