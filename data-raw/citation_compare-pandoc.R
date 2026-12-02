# data-raw/citation_compare-pandoc.R
#
# Whether the audit reads the citation keys pandoc renders (#72;
# research/citation-extraction.md). For each chapter file it takes the keys
# the audit's extractor reads (.cit_keys_file(): code chunks, YAML front matter
# and one-line HTML comments left out, keys under 8 characters dropped) and pandoc's
# `Cite` elements from the same file with its code chunks stripped, then
# compares the two as multisets of keys. In a .qmd, pandoc's Cite elements for
# Quarto cross-references are dropped first, since Quarto renders them as
# cross-references, not citations.
#
# Prints totals and each key that differs, with how many files it differs in,
# never a file or report name: the reports are other people's. Run from the
# package root, with pandoc on the PATH:
#
#   Rscript data-raw/citation_compare-pandoc.R <report dir> [<report dir> ...]

pkgload::load_all(quiet = TRUE)   # the source tree, not an installed cred

dirs <- commandArgs(trailingOnly = TRUE)
stopifnot(length(dirs) > 0L, all(dir.exists(dirs)), nzchar(Sys.which("pandoc")))
cat("pandoc:", system2("pandoc", "--version", stdout = TRUE)[1L], "\n")

pandoc_keys <- function(f) {
  tf <- tempfile(fileext = ".md")
  on.exit(unlink(tf))
  writeLines(crd_chnk_strip(readLines(f, warn = FALSE, encoding = "UTF-8")), tf)
  js <- system2("pandoc", c(
    "--from", "markdown+autolink_bare_uris+tex_math_single_backslash",   # rmarkdown's reader
    "--to", "json", shQuote(tf)
  ), stdout = TRUE)
  keys <- character()
  walk <- function(x) {
    if (!is.list(x)) return(invisible())
    if (identical(x$t, "Cite")) for (ct in x$c[[1L]]) keys <<- c(keys, ct$citationId)
    for (e in x) walk(e)
  }
  walk(jsonlite::fromJSON(paste(js, collapse = ""), simplifyVector = FALSE))
  keys
}

files <- unlist(lapply(dirs, list.files, pattern = "^[0-9]{4}-.*\\.(Rmd|qmd)$",
                       full.names = TRUE))
n_ours <- 0L
n_pandoc <- 0L
extra <- list()    # keys the audit reads more often than pandoc
missed <- list()   # keys pandoc reads more often than the audit
for (f in files) {
  ours <- .cit_keys_file(f)
  theirs <- pandoc_keys(f)
  if (grepl("[.]qmd$", f, ignore.case = TRUE)) {
    xref <- paste0("^(", paste(.quarto_ref_types, collapse = "|"), ")-")
    theirs <- theirs[!grepl(xref, theirs, ignore.case = TRUE)]
  }
  n_ours <- n_ours + length(ours)
  n_pandoc <- n_pandoc + length(theirs)
  lv <- union(ours, theirs)
  d <- table(factor(ours, lv)) - table(factor(theirs, lv))
  for (k in names(d)[d > 0]) extra[[k]] <- c(extra[[k]], f)
  for (k in names(d)[d < 0]) missed[[k]] <- c(missed[[k]], f)
}

cat(length(dirs), "reports,", length(files), "chapter files\n")
cat("keys the audit reads:", n_ours, " pandoc Cite keys:", n_pandoc, "\n")
cat("\naudit reads, pandoc does not (key: files):\n")
for (k in names(extra)) cat(" ", k, ":", length(unique(extra[[k]])), "\n")
cat("\npandoc reads, audit does not (key: files):\n")
for (k in names(missed)) cat(" ", k, ":", length(unique(missed[[k]])), "\n")
