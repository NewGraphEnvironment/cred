# rmd.R — functions for reading and processing R Markdown files

#' Strip fenced code chunks from a character vector of lines
#'
#' Replaces every line inside a ```` ``` ````...```` ``` ```` fenced block
#' (including the fence lines themselves) with an empty string, so that
#' citation-key patterns inside code are not matched.
#'
#' @param lines `character` vector of lines from an Rmd file.
#' @return `character` vector the same length as `lines`, with code-chunk
#'   lines replaced by `""`.
#' @export
#' @examples
#' lines <- c("text", "```r", "@key", "```", "more text")
#' crd_chnk_strip(lines)
crd_chnk_strip <- function(lines) {
  chk::chk_character(lines)
  in_chunk <- FALSE
  for (i in seq_along(lines)) {
    if (grepl("^```", lines[i])) {
      in_chunk <- !in_chunk
      lines[i] <- ""
    } else if (in_chunk) {
      lines[i] <- ""
    }
  }
  lines
}

#' Extract citations with paraphrase context from an Rmd file
#'
#' Reads an Rmd file, strips code chunks, joins each paragraph's lines, then
#' finds every `@citekey` occurrence and returns the surrounding sentence as a
#' paraphrase. Joining first means a sentence hard-wrapped over several lines
#' is returned whole, not as the one line the key sits on.
#'
#' A paragraph is a run of non-blank lines, read as pandoc reads it. A blank
#' line, a code chunk, a horizontal rule or a fenced div's fence (`:::`) ends
#' one. A heading or table row after a blank line is a block of its own; a list or
#' blockquote after a blank line starts a block, each list item its own, and a
#' blockquote's lines are joined without their `>` markers. In the middle of a
#' paragraph none of these markers starts anything, so a wrapped line that
#' opens with `2019. ` or `> 5` stays in its sentence. A leading YAML front
#' matter block is skipped. Each unique (paragraph, key) combination
#' produces one row; a key cited in two sentences of one paragraph gets both
#' sentences in one paraphrase, as [crd_sent_ext_key()] returns them.
#'
#' @param rmd_file `character(1)` path to an `.Rmd` file.
#' @param min_key_chars `integer(1)` minimum citation key length to keep.
#'   Shorter matches are likely false positives (e.g. stray `@r`).
#'   Default `8L`.
#' @return A [tibble][tibble::tibble] with columns `line_num`
#'   (`integer`, the line of the key's first occurrence in its paragraph),
#'   `citation_key` (`character`), `paraphrase` (`character`).
#' @export
#' @examples
#' rmd <- tempfile(fileext = ".Rmd")
#' writeLines(c(
#'   "Beaver dams raise summer water tables and slow",
#'   "the flow of small streams [@jones2019BeaverEcology]."
#' ), rmd)
#' crd_cit_ext_rmd(rmd)
crd_cit_ext_rmd <- function(rmd_file, min_key_chars = 8L) {
  chk::chk_file(rmd_file)
  chk::chk_whole_number(min_key_chars)
  chk::chk_gt(min_key_chars, 0L)

  rows <- .cit_ext_rmd(rmd_file, min_key_chars)
  rows$legacy_paraphrase <- NULL
  rows
}

# crd_cit_ext_rmd() plus `legacy_paraphrase`, a list column: what the
# line-by-line extractor before cred 0.11.0 wrote for the key, one
# crd_sent_ext_key() per line of the paragraph the key sits on (that extractor
# wrote a row per line). crd_aud_upd() joins on it so an audit written then
# keeps its reviews.
.cit_ext_rmd <- function(rmd_file, min_key_chars = 8L) {
  lines <- readLines(rmd_file, warn = FALSE, encoding = "UTF-8")
  lines <- crd_chnk_strip(lines)
  lines <- .yaml_strip(lines)
  paras <- .rmd_paragraphs(lines)

  key_pat <- "@([A-Za-z][A-Za-z0-9_:./-]+)"
  rows <- list()

  for (p in paras) {
    m <- stringr::str_match_all(p$text, key_pat)[[1]]
    if (nrow(m) == 0L) next
    pos <- stringr::str_locate_all(p$text, key_pat)[[1]][, "start"]

    keys <- gsub("[.,:;!?]+$", "", m[, 2L])
    keep <- nchar(keys) >= min_key_chars
    keys <- keys[keep]
    pos  <- pos[keep]
    if (length(keys) == 0L) next

    for (key in unique(keys)) {
      key_lines <- unique(p$line[findInterval(pos[keys == key], p$offset)])
      rows[[length(rows) + 1L]] <- tibble::tibble(
        line_num          = key_lines[1L],
        citation_key      = key,
        paraphrase        = crd_sent_ext_key(p$text, key),
        legacy_paraphrase = list(unique(vapply(
          key_lines, function(l) crd_sent_ext_key(lines[l], key), character(1L)
        )))
      )
    }
  }

  if (length(rows) == 0L) {
    return(tibble::tibble(
      line_num          = integer(),
      citation_key      = character(),
      paraphrase        = character(),
      legacy_paraphrase = list()
    ))
  }
  dplyr::bind_rows(rows)
}

# Blank a leading YAML front matter block, so its fields are not read as prose.
.yaml_strip <- function(lines) {
  if (length(lines) < 2L || trimws(lines[1L]) != "---") return(lines)
  end <- which(trimws(lines[-1L]) %in% c("---", "..."))[1L] + 1L
  if (is.na(end)) return(lines)
  lines[seq_len(end)] <- ""
  lines
}

#' Split Rmd lines into paragraphs, joining hard-wrapped lines
#'
#' Returns a list with one element per paragraph: `text` (its lines trimmed
#' and joined by single spaces), `line` (the line numbers it spans) and
#' `offset` (the character position in `text` where each line starts), so a
#' match position maps back to its line with `findInterval()`.
#' @noRd
.rmd_paragraphs <- function(lines) {
  # A fenced div's fence (`::: {.note}`, `:::`) and a bare `>` line hold no
  # prose and end the paragraph before them, as pandoc reads them.
  is_break   <- !nzchar(trimws(lines)) |
    grepl("^\\s*(-{3,}|\\*{3,}|_{3,})\\s*$", lines) |
    grepl("^\\s*:{3,}", lines) |
    grepl("^\\s*>\\s*$", lines)
  is_alone   <- grepl("^\\s*(#|\\|)", lines)
  is_list    <- grepl("^\\s*([-*+]\\s|[0-9]+[.)]\\s)", lines)
  is_quote   <- grepl("^\\s*>", lines)

  # As pandoc reads it: a heading, table row, list or blockquote
  # starts a block only after a blank line (or a heading), so a wrapped line
  # that happens to open with "2019. ", "12) ", "> 5" or "#" stays in its
  # paragraph. Inside a list a list marker starts the next item, and inside a
  # blockquote a `>` line continues it.
  id    <- rep(NA_integer_, length(lines))
  kind  <- character()
  cur   <- 0L
  open  <- FALSE
  for (i in seq_along(lines)) {
    if (is_break[i]) {
      open <- FALSE
      next
    }
    k <- if (is_alone[i]) "alone" else if (is_list[i]) "list" else
      if (is_quote[i]) "quote" else "para"
    starts <- !open || (k == "list" && kind[cur] == "list")
    if (starts) {
      cur <- cur + 1L
      kind[cur] <- k
    }
    id[i] <- cur
    open  <- !(starts && k == "alone")
  }

  lapply(split(seq_along(lines), id), function(idx) {
    parts <- trimws(lines[idx])
    if (kind[id[idx[1L]]] == "quote") parts <- sub("^>\\s?", "", parts)
    list(
      text   = paste(parts, collapse = " "),
      line   = idx,
      offset = cumsum(c(1L, nchar(parts[-length(parts)]) + 1L))
    )
  })
}

#' Replace scalar inline R expressions in a string
#'
#' Searches for `` `r <expr>` `` patterns where `<expr>` is a simple
#' `format(var, ...)` or bare variable name, looks up `var` from
#' scalar assignments (`var <- value`) in the same file, and substitutes
#' the formatted value. Non-scalar or unresolvable expressions are left
#' unchanged.
#'
#' @param text `character(1)` string potentially containing inline R.
#' @param rmd_file `character(1)` path to the Rmd file to scan for
#'   scalar assignments.
#' @return `character(1)` with resolvable inline expressions substituted.
#' @export
#' @examples
#' \dontrun{
#' crd_inl_rend(
#'   "optimum was `r format(optimum_lower, big.mark = \",\")`",
#'   "0100-intro.Rmd"
#' )
#' }
crd_inl_rend <- function(text, rmd_file) {
  chk::chk_string(text)
  chk::chk_file(rmd_file)

  lines <- readLines(rmd_file, warn = FALSE, encoding = "UTF-8")

  # Build lookup of scalar assignments: var <- number
  scalars <- list()
  assign_pat <- "^\\s*([A-Za-z][A-Za-z0-9_.]*) <- ([0-9]+(?:\\.[0-9]+)?)\\s*$"
  for (ln in lines) {
    m <- regmatches(ln, regexec(assign_pat, ln))[[1]]
    if (length(m) == 4L) scalars[[m[2L]]] <- as.numeric(m[3L])
  }

  # Replace `r format(var, big.mark = ",")` and `r var`
  inline_pat <- "`r ([^`]+)`"
  gsub(inline_pat, function(expr_raw) {
    expr <- sub("`r ([^`]+)`", "\\1", expr_raw)
    # bare variable
    if (expr %in% names(scalars)) {
      return(format(scalars[[expr]], big.mark = ","))
    }
    # format(var, big.mark = ",") style
    m <- regmatches(expr, regexec("^format\\(([A-Za-z][A-Za-z0-9_.]*)", expr))[[1]]
    if (length(m) == 2L && m[2L] %in% names(scalars)) {
      return(format(scalars[[m[2L]]], big.mark = ","))
    }
    expr_raw  # leave unchanged
  }, text, perl = TRUE)
}
