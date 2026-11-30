# sentence.R — sentence extraction around a citation key

#' Extract the sentence(s) containing a specific citation key
#'
#' Splits a paragraph of Rmd prose (or a single line) into sentence
#' fragments and returns the fragment(s) that contain `@key`. Falls back to
#' the full trimmed input when the extracted fragment is too short or starts
#' mid-sentence (lowercase first character). [crd_cit_ext_rmd()] passes whole
#' paragraphs, with hard-wrapped lines already joined.
#'
#' The split consumes the period between two sentences, so a sentence
#' followed by another is returned without its closing period.
#'
#' When the key is cited in several sentences of its input, they are all
#' returned, joined by a space. [crd_cit_ext_rmd()] gives each sentence a row
#' of its own instead; this joined form is what cred 0.11 to 0.13 wrote for a
#' paragraph, and [crd_aud_upd()] uses it to recognise such a row in an older
#' audit.
#'
#' **Split rules** (applied outside `[...]` citation bracket groups):
#' - `. [Capital]` — period followed by a capital letter, excluding
#'   common abbreviations (`et al.`, `Dr.`, `Mr.`, `St.`).
#' - `. @key` — period followed by a narrative citation, so that
#'   sentences of the form `@author documented...` are correctly
#'   isolated.
#'
#' The lookahead `(?![^[]*\])` prevents splitting inside `[@k1; @k2]`
#' by checking that a `]` is not reachable without first crossing a `[`.
#'
#' @param line `character(1)` a paragraph or line of Rmd prose.
#' @param key `character(1)` BBT citation key (without leading `@`).
#' @param min_chars `integer(1)` minimum fragment length before falling
#'   back to the full input. Default `40L`.
#' @return `character(1)` trimmed sentence fragment, or the full input when
#'   the fragment is uninformative.
#' @export
#' @examples
#' line <- paste(
#'   "@smith2020 documented X; @jones2021 confirmed Y.",
#'   "@brown2022 extended the finding."
#' )
#' crd_sent_ext_key(line, "jones2021")
#' crd_sent_ext_key(line, "brown2022")
crd_sent_ext_key <- function(line, key, min_chars = 40L) {
  chk::chk_string(line)
  chk::chk_string(key)
  chk::chk_whole_number(min_chars)

  frags <- .sent_frags(line)$frag
  if (length(frags) == 0L) return(stringr::str_trim(line))

  has_key <- .sent_cites(frags, key) > 0L
  if (!any(has_key)) return(stringr::str_trim(line))

  out <- stringr::str_trim(paste(frags[has_key], collapse = " "))
  if (.sent_informative(out, min_chars)) out else stringr::str_trim(line)
}

# Sentence boundaries, applied outside `[...]` citation bracket groups (see
# crd_sent_ext_key()).
.sent_pat_split <- paste0(
  # Rule 1: period + Capital, excluding common abbreviations
  "(?<! al)",           # not "et al."
  "(?<![A-Z][a-z])",    # not "Dr.", "Mr.", "St."
  "(?<=[a-z0-9\\]])",   # preceded by lowercase, digit, or ]
  "\\. +",
  "(?=[A-Z][a-zA-Z])",  # followed by Capital + letter
  "(?![^[]*\\])",       # not inside [...]
  "|",
  # Rule 2: period + @key (narrative citation starts sentence)
  "(?<=\\.) +(?=@[A-Za-z])(?![^[]*\\])"
)

# The sentence fragments crd_sent_ext_key() splits `text` into (`frag`, empty
# ones dropped) and the character position in `text` where each starts
# (`start`). strsplit() searches the remainder after each split, so its split
# points are kept as they are and each fragment is located by a fixed search
# forward from the end of the one before.
.sent_frags <- function(text) {
  frags <- unlist(strsplit(text, .sent_pat_split, perl = TRUE))
  frags <- frags[nzchar(frags)]
  start <- integer(length(frags))
  from <- 1L
  for (i in seq_along(frags)) {
    at <- regexpr(frags[i], substring(text, from), fixed = TRUE)
    start[i] <- from + as.integer(at) - 1L
    from <- start[i] + nchar(frags[i])
  }
  list(frag = frags, start = start)
}

# How many times each of `frags` cites `key`, by crd_sent_ext_key()'s matcher:
# `@key` followed by anything but a letter, digit or underscore, so
# `[@key-suppl]` counts as citing `key`.
.sent_cites <- function(frags, key) {
  pat <- paste0("@", key, "(?:[^A-Za-z0-9_]|$)")
  m <- gregexpr(pat, frags, perl = TRUE)
  vapply(m, function(x) sum(x > 0L), integer(1L))
}

# Whether an extracted sentence can stand alone: at least `min_chars` long and
# not starting lower-case or with markup. crd_sent_ext_key() returns its whole
# input otherwise.
.sent_informative <- function(x, min_chars = 40L) {
  nchar(x) >= min_chars && !grepl("^[a-z*_`\\-]", x)
}
