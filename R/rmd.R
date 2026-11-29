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
#' matter block is skipped.
#'
#' Each paragraph is split into sentences by the rules [crd_sent_ext_key()]
#' uses, and each (sentence, key) gives one row, so a key cited in two
#' sentences of one paragraph gets a row for each, checked on its own. Rows
#' come in sentence order, then in the order the keys appear in the sentence.
#' A sentence too short to stand alone (under 40 characters, or starting
#' lower-case or with markup) gives the whole paragraph instead, the same text
#' for every key it cites; two such sentences of one key are one row.
#'
#' @param rmd_file `character(1)` path to an `.Rmd` file.
#' @param min_key_chars `integer(1)` minimum citation key length to keep.
#'   Shorter matches are likely false positives (e.g. stray `@r`).
#'   Default `8L`.
#' @return A [tibble][tibble::tibble] with columns `line_num`
#'   (`integer`, the line of the key's first occurrence in its sentence),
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
  rows[, c("line_num", "citation_key", "paraphrase")]
}

# crd_cit_ext_rmd() plus four columns crd_aud_upd() needs to carry an older
# audit's reviews, each about the texts an older cred wrote for the key:
#
# - `legacy_paraphrase` (list): what the line-by-line extractor before cred
#   0.11.0 wrote, crd_sent_ext_key() of each line the sentence cites the key
#   on. For a key cited in one sentence this is what it always was.
# - `wider_paraphrase` (list): texts holding this sentence with another one it
#   read as citing the key: crd_sent_ext_key() of the paragraph (what cred 0.11
#   to 0.13 wrote) and of each line holding two such sentences (before 0.11),
#   where they differ from the row's paraphrase. Such a line's text is in both
#   lists: crd_aud_upd() splits from it when the audit holds it, and the line
#   upgrade, which needs every line found, carries nothing when it does not.
# - `fell_back`: the sentence cannot stand alone, so the paraphrase is the
#   paragraph.
# - `n_cite`: how many times the sentence cites the key, by the key matcher
#   crd_sent_ext_key() uses.
# - `sentence` (list): the sentence itself, which differs from the paraphrase
#   only when it fell back; crd_aud_upd() judges such a row by it.
#
# Older texts are classified with crd_sent_ext_key()'s own matcher, which read
# `[@key-suppl]` as citing `key`, because that matcher wrote them.
.cit_ext_rmd <- function(rmd_file, min_key_chars = 8L) {
  lines <- readLines(rmd_file, warn = FALSE, encoding = "UTF-8")
  lines <- crd_chnk_strip(lines)
  lines <- .yaml_strip(lines)
  paras <- .rmd_paragraphs(lines)

  key_pat <- "@([A-Za-z][A-Za-z0-9_:./-]+)"
  rows <- list()
  # Whether a line held more than one sentence citing the key, by the old
  # matcher, so that its old text held this sentence with another
  line_multi <- function(l, key) {
    sum(.sent_cites(.sent_frags(lines[l])$frag, key) > 0L) > 1L
  }

  for (p in paras) {
    m <- stringr::str_match_all(p$text, key_pat)[[1]]
    if (nrow(m) == 0L) next
    pos <- stringr::str_locate_all(p$text, key_pat)[[1]][, "start"]

    keys <- gsub("[.,:;!?]+$", "", m[, 2L])
    keep <- nchar(keys) >= min_key_chars
    keys <- keys[keep]
    pos  <- pos[keep]
    if (length(keys) == 0L) next

    fr   <- .sent_frags(p$text)
    sent <- pmax(findInterval(pos, fr$start), 1L)
    para_rows <- list()
    # Sentence order, then each key's first place in its sentence
    for (s in unique(sent)) {
      for (key in unique(keys[sent == s])) {
        at <- pos[sent == s & keys == key]
        key_lines <- unique(p$line[findInterval(at, p$offset)])
        sentence <- stringr::str_trim(fr$frag[s])
        informative <- .sent_informative(sentence)
        para_text <- if (informative) sentence else stringr::str_trim(p$text)
        multi <- vapply(key_lines, line_multi, logical(1L), key = key)
        wider <- c(
          crd_sent_ext_key(p$text, key),
          vapply(key_lines[multi], function(l) crd_sent_ext_key(lines[l], key), character(1L))
        )
        para_rows[[length(para_rows) + 1L]] <- tibble::tibble(
          line_num          = key_lines[1L],
          citation_key      = key,
          paraphrase        = para_text,
          legacy_paraphrase = list(unique(vapply(
            key_lines, function(l) crd_sent_ext_key(lines[l], key), character(1L)
          ))),
          wider_paraphrase  = list(unique(wider[wider != para_text])),
          fell_back         = !informative,
          n_cite            = .sent_cites(fr$frag[s], key),
          sentence          = list(sentence)
        )
      }
    }
    rows <- c(rows, list(.collapse_claims(dplyr::bind_rows(para_rows),
                                          c("citation_key", "paraphrase"))))
  }

  if (length(rows) == 0L) {
    return(tibble::tibble(
      line_num          = integer(),
      citation_key      = character(),
      paraphrase        = character(),
      legacy_paraphrase = list(),
      wider_paraphrase  = list(),
      fell_back         = logical(),
      n_cite            = integer(),
      sentence          = list()
    ))
  }
  dplyr::bind_rows(rows)
}

# One row per distinct combination of `by`, the first in order, with the old
# texts of every row it stands for united, `fell_back` true if any was, and
# `n_cite` the smallest. Two sentences of a key that each fall back to the
# paragraph, or a sentence repeated, are one claim.
.collapse_claims <- function(rows, by) {
  k <- do.call(paste, c(unname(as.list(rows[by])), sep = "\r"))
  first <- !duplicated(k)
  for (col in c("legacy_paraphrase", "wider_paraphrase", "sentence")) {
    rows[[col]] <- lapply(k, function(x) unique(unlist(rows[[col]][k == x])))
  }
  rows$fell_back <- vapply(k, function(x) any(rows$fell_back[k == x]), logical(1L),
                           USE.NAMES = FALSE)
  rows$n_cite <- vapply(k, function(x) min(rows$n_cite[k == x]), integer(1L),
                        USE.NAMES = FALSE)
  rows[first, , drop = FALSE]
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
