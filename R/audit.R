# audit.R — audit CSV creation, updating, and risk scoring

# Canonical column order for audit CSVs. Human-edited columns first for
# readable git diffs; long text and JSON columns last.
.audit_col_order <- c(
  "section", "claim_group", "citation_key", "verified", "notes",
  "review_score", "review_flag", "group_flag", "abstract_check", "claim_type",
  "paraphrase", "paraphrase_eval", "quote",
  "page_or_section", "candidate_quotes", "row_id"
)

# Reorder columns to canonical order. Unknown columns appended at end.
.reorder_cols <- function(d) {
  present <- intersect(.audit_col_order, names(d))
  extra   <- setdiff(names(d), .audit_col_order)
  d[, c(present, extra), drop = FALSE]
}

#' Write a citation audit CSV scaffold from a directory of Rmd files
#'
#' Scans all chapter Rmd files (those beginning with four digits), extracts
#' every inline citation with paraphrase context, and writes a CSV with blank
#' columns for manual verification. Each row is one (sentence, key), as
#' [crd_cit_ext_rmd()] returns them: a key cited in two sentences of a
#' paragraph gets two rows.
#'
#' Rows that share one claim, a sentence citing several sources such as
#' `[@a; @b; @c]`, share a `claim_group`: an integer numbered in document
#' order, one per `(section, paraphrase)`, so the claim can be reviewed once
#' against each of its sources. [crd_aud_upd()] keeps the numbers stable.
#'
#' @param rmd_dir `character(1)` directory containing Rmd files.
#'   Default `"."`.
#' @param out_file `character(1)` path for the output CSV.
#'   Default `"citation_audit.csv"`.
#' @param pattern `character(1)` regex to select chapter files.
#'   Default `"^[0-9]{4}-.*\\.Rmd$"`, bookdown's numbered chapters. For Quarto
#'   chapters use `"^[0-9]{4}-.*\\.qmd$"`: a chapter's number orders it, and
#'   Quarto's cross-references (`@sec-x`, `@fig-x`) are not read as citations.
#' @param exclude `character(1)` regex for files to skip.
#'   Default skips references, session-info, and change-log chapters.
#' @return Invisibly returns the written [tibble][tibble::tibble].
#' @export
#' @examples
#' \dontrun{
#' crd_aud_write(rmd_dir = ".", out_file = "background/citation_audit.csv")
#' }
crd_aud_write <- function(
    rmd_dir  = ".",
    out_file = "citation_audit.csv",
    pattern  = "^[0-9]{4}-.*\\.Rmd$",
    exclude  = "(references|session-info|report-change-log)") {

  chk::chk_dir(rmd_dir)
  chk::chk_string(out_file)
  chk::chk_string(pattern)
  chk::chk_string(exclude)

  result <- .aud_scan(rmd_dir, pattern, exclude)
  if (is.null(result)) return(invisible(NULL))
  result <- result[, !names(result) %in% .scan_hidden, drop = FALSE]

  result <- .reorder_cols(result)
  readr::write_csv(result, out_file, na = "")
  message("Wrote ", nrow(result), " rows to ", out_file)
  invisible(result)
}

# The columns .aud_scan() adds for crd_aud_upd(), never written to an audit
.scan_hidden <- c(".legacy", ".wider", ".fell_back", ".sentence")

# The rows crd_aud_write() writes, plus the columns crd_aud_upd() needs to
# recognise what an older cred wrote for each row (.cit_ext_rmd() describes
# them): `.legacy`, `.wider`, `.fell_back` and `.sentence`. NULL, with a
# warning, when no Rmd file matches.
.aud_scan <- function(rmd_dir, pattern, exclude) {
  rmd_files <- list.files(rmd_dir, pattern = pattern, full.names = TRUE)
  # The file name only: a folder above the chapters named like an excluded
  # chapter (a `references/` parent, say) would otherwise drop them all
  rmd_files <- rmd_files[!grepl(exclude, basename(rmd_files))]
  rmd_files <- rmd_files[order(.chapter_order(rmd_files))]

  if (length(rmd_files) == 0L) {
    warning("No Rmd files matched in ", rmd_dir)
    return(invisible(NULL))
  }

  all_rows <- lapply(rmd_files, function(f) {
    message("Scanning: ", basename(f))
    rows <- .cit_ext_rmd(f)
    if (nrow(rows) == 0L) return(NULL)
    dplyr::mutate(rows,
      section       = .section_name(f),
      chapter_order = .chapter_order(f),
      .before       = 1L
    )
  })

  rows <- dplyr::arrange(dplyr::bind_rows(all_rows),
                         .data$chapter_order, .data$line_num)
  # One row per (section, citation_key, paraphrase). A sentence repeated in
  # two paragraphs of a section keeps the old paraphrases of both.
  .collapse_claims(rows, c("section", "citation_key", "paraphrase")) |>
    dplyr::select("section", "citation_key", "paraphrase",
                  .legacy = "legacy_paraphrase", .wider = "wider_paraphrase",
                  .fell_back = "fell_back", .sentence = "sentence") |>
    dplyr::mutate(
      claim_group     = .claim_group_ids(.data$section, .data$paraphrase),
      quote           = NA_character_,
      claim_type      = NA_character_,
      page_or_section = NA_character_,
      verified        = NA_character_,
      notes           = NA_character_,
      row_id      = seq_len(dplyr::n())
    )
}

#' Update an existing audit CSV preserving manual columns
#'
#' Re-extracts citations from Rmd files and merges with an existing audit CSV,
#' preserving any manually filled `quote`, `claim_type`, `page_or_section`,
#' `verified`, and `notes` values. New rows are appended with blank manual
#' columns; rows no longer present in the Rmd are dropped.
#'
#' A review (a human verdict, or notes) that no row of the updated audit
#' takes is named in a warning when an edited sentence resembled it but could
#' not take it, or when its row held more than one claim and its key is still
#' cited in the section, so it can be done again; one whose sentence is simply
#' gone is dropped.
#'
#' A claim keeps its `claim_group` number: each claim takes the number its
#' matched rows carried, and a new claim gets the next number above any used
#' before, so inserting a sentence does not renumber the rest. When two claims
#' would take one number (a claim split in two), the first in document order
#' keeps it. An audit written before `claim_group` existed is numbered in
#' document order.
#'
#' Scores are not carried: `review_score`, `review_flag` and `group_flag` are
#' dropped, so run [crd_aud_score()] after an update.
#'
#' An audit written by cred before 0.14.0 holds one row for a key cited in
#' several sentences of a paragraph, where each sentence now has its own row.
#' On its first update each sentence takes over that row by its exact text
#' (nothing is matched fuzzily here either). A `yes` goes to each sentence,
#' with its quote and page, when every old row holding the sentence says
#' `yes`, the sentence stands alone (one too short falls back to its
#' paragraph, which can hold sentences the reviewer never saw in the claim),
#' and no old row holds a piece of it on its own; a `no`, `corrected` or
#' `context`, or a `yes` failing those tests, does not say which sentence it
#' was about, so the row is left unreviewed and a warning names the review.
#' Notes and `claim_type` go to each sentence, and a machine verdict is
#' cleared for [crd_aud_verify_all()] to redo. Run this update before editing
#' the Rmd: a sentence edited since cannot be recognised, and its review is
#' named instead.
#'
#' An audit written by cred before 0.11.0 (one with no `claim_group` column)
#' from hard-wrapped Rmd holds a row for each line a key sat on, where the
#' paragraph now gives one row. On its first update, each of those lines is
#' matched to the old row holding exactly its old text; nothing is matched
#' fuzzily here, so no review can move onto another claim. The joined row
#' takes a human verdict only when its whole sentence or every line matched,
#' and every old row holding one of its texts (whichever new row took it)
#' holds the same verdict; otherwise it is left unreviewed with a warning. Notes are kept, and a machine verdict, matched
#' against a fragment, is cleared for [crd_aud_verify_all()] to redo. Every
#' human review this update could not place (a line edited since, say) is
#' named in a warning, to be done again on the joined text.
#'
#' @param out_file `character(1)` path to the existing audit CSV.
#' @param rmd_dir `character(1)` directory containing Rmd files.
#'   Default `"."`.
#' @param min_similarity `numeric(1)` minimum token-overlap score (0–1) for
#'   fuzzy matching when a paraphrase changes between updates. Rows that fail
#'   the exact join are matched to existing rows with the same
#'   `(section, citation_key)` by token similarity. Only rows no other match
#'   claimed take part, and only single claims: an existing row holding one
#'   sentence that cites the key once, and a new sentence that stands alone
#'   (one too short to stand alone never inherits this way). Which claim a
#'   row holding more made (a paragraph, a joined pair of sentences, a
#'   sentence citing the key twice) cannot be told from its words, so such a
#'   row is never matched by similarity, and its review is named. Each new
#'   sentence takes the existing row it fits best, or nothing when that row is
#'   unreviewed or already taken, when two rows fit it equally, or when a row
#'   holding more than one claim fits it as well without holding that row's
#'   text (its own old row was the wider one). A reviewed row that several
#'   edited sentences want goes to none of them, and a warning names it. Set
#'   to `1` to disable fuzzy matching. Default `0.4`.
#' @inheritParams crd_aud_write
#' @return Invisibly returns the updated [tibble][tibble::tibble].
#' @export
#' @examples
#' \dontrun{
#' crd_aud_upd("background/citation_audit.csv")
#' }
crd_aud_upd <- function(
    out_file = "citation_audit.csv",
    rmd_dir  = ".",
    pattern  = "^[0-9]{4}-.*\\.Rmd$",
    exclude  = "(references|session-info|report-change-log)",
    min_similarity = 0.4) {

  chk::chk_file(out_file)
  chk::chk_dir(rmd_dir)

  existing <- readr::read_csv(out_file, show_col_types = FALSE)
  # The group each existing row belonged to, carried through the joins below
  # so a claim keeps its number, and each row's position, so no existing row
  # is matched twice.
  existing$.old_group <- if ("claim_group" %in% names(existing)) {
    as.integer(existing$claim_group)
  } else {
    rep(NA_integer_, nrow(existing))
  }
  existing$.row <- seq_len(nrow(existing))
  # Written before cred 0.11.0, which added claim_group to every audit
  migrate <- !"claim_group" %in% names(existing)
  manual_cols <- c("quote", "claim_type", "page_or_section", "verified", "notes",
                   "candidate_quotes", "abstract_check")
  human_reviewed <- c("yes", "no", "corrected", "context")
  # A column deleted by hand reads as empty, not as missing
  for (col in manual_cols) {
    if (!col %in% names(existing)) existing[[col]] <- rep(NA_character_, nrow(existing))
  }

  fresh <- .aud_scan(rmd_dir, pattern, exclude)
  if (is.null(fresh)) stop("No Rmd files matched in ", rmd_dir, call. = FALSE)

  # Drop manual columns from fresh so existing values take precedence on join
  fresh_keys <- dplyr::select(fresh, "section", "citation_key", "paraphrase",
                              "row_id", dplyr::all_of(.scan_hidden))

  merged <- dplyr::left_join(
    fresh_keys,
    dplyr::select(existing, "section", "citation_key", "paraphrase",
                  dplyr::any_of(manual_cols), ".old_group", ".row"),
    by = c("section", "citation_key", "paraphrase")
  )
  # Ensure all manual columns exist (NA for new rows)
  for (col in manual_cols) {
    if (!col %in% names(merged)) merged[[col]] <- NA_character_
  }
  used <- merged$.row[!is.na(merged$.row)]

  # Existing rows with the same (section, citation_key) not yet matched
  same_claim <- function(i) {
    !existing$.row %in% used &
      !is.na(existing$section) & existing$section == merged$section[i] &
      !is.na(existing$citation_key) &
      existing$citation_key == merged$citation_key[i]
  }

  # What a person did on an old row: a human verdict, or notes, which only
  # the review app writes and crd_aud_verify_all() does not redo.
  person <- (!is.na(existing$verified) & existing$verified %in% human_reviewed) |
    !is.na(existing$notes)
  label <- function(r) {
    paste0(existing$section[r], ": ", existing$citation_key[r], " (",
           ifelse(!is.na(existing$verified[r]) & existing$verified[r] %in% human_reviewed,
                  existing$verified[r], "notes"), ")", collapse = "; ")
  }
  same_key <- function(i) {
    !is.na(existing$section) & existing$section == merged$section[i] &
      !is.na(existing$citation_key) & existing$citation_key == merged$citation_key[i]
  }

  # --- Rows split from one that held several sentences (#65) ---
  # cred before 0.14.0 wrote one row for a key cited in several sentences of
  # a paragraph (or, before 0.11.0, of a line), holding them all; each
  # sentence now has its own row. A sentence no join matched whose wider text
  # (`.wider`: what that cred wrote for it) is exactly an old row's text takes
  # over that row, its ancestor. An ancestor serves every sentence that names
  # it. A verdict on several sentences does not say which one it was about,
  # so only a `yes` is carried, with its quote and page, and only when every
  # ancestor holds it, the sentence stands alone (it did not fall back to its
  # paragraph, which can hold sentences the reviewer never saw in the claim),
  # and no old row holds a piece of the sentence on its own (`.legacy` texts
  # outside `.wider`: the sentence was then judged in two pieces). Any other
  # human verdict is named in a warning. Notes, claim_type and the group go
  # to each sentence either way; a machine verdict is cleared for
  # crd_aud_verify_all() to redo. An old row the exact join gave to a
  # sentence that fell back to its paragraph still serves: that row's text is
  # the paragraph, so its sibling sentences split from it, and it keeps its
  # own review.
  kept_whole <- merged$.row[!is.na(merged$.row) & merged$.fell_back]
  split_rows <- which(is.na(merged$.row) & lengths(merged$.wider) > 0L)
  anc <- lapply(split_rows, function(i) {
    existing$.row[same_key(i) & !is.na(existing$paraphrase) &
                    existing$paraphrase %in% merged$.wider[[i]] &
                    (!existing$.row %in% used | existing$.row %in% kept_whole)]
  })
  split_rows <- split_rows[lengths(anc) > 0L]
  anc <- anc[lengths(anc) > 0L]
  used <- c(used, unlist(anc))
  split_named <- integer()
  for (m in seq_along(split_rows)) {
    i <- split_rows[m]
    a <- match(anc[[m]], existing$.row)
    piece_text <- setdiff(merged$.legacy[[i]], c(merged$.wider[[i]], merged$paraphrase[i]))
    pieces <- which(same_key(i) & !is.na(existing$paraphrase) &
                      existing$paraphrase %in% piece_text)
    used <- c(used, existing$.row[pieces])
    av <- existing$verified[a]
    carry <- all(!is.na(av) & av == "yes") && !merged$.fell_back[i] && length(pieces) == 0L
    for (col in manual_cols) merged[[col]][i] <- NA
    if (carry) {
      merged$verified[i] <- "yes"
      merged$quote[i] <- .join_distinct(existing$quote[a], " | ")
      merged$page_or_section[i] <- .join_distinct(existing$page_or_section[a], "; ")
    } else {
      named <- c(a[!existing$.row[a] %in% kept_whole], pieces)
      named <- named[!is.na(existing$verified[named]) &
                       existing$verified[named] %in% human_reviewed]
      split_named <- c(split_named, existing$.row[named])
    }
    e <- existing[c(a, pieces), , drop = FALSE]
    merged$notes[i] <- .join_distinct(e$notes, " | ")
    merged$claim_type[i] <- .riskiest_type(e$claim_type)
    merged$.old_group[i] <- c(e$.old_group[!is.na(e$.old_group)], NA_integer_)[1L]
    merged$.row[i] <- e$.row[1L]
  }
  split_named <- unique(split_named)
  if (length(split_named) > 0L) {
    warning(
      "Rows that held several sentences of one paragraph now give a row per ",
      "sentence, and only a `yes` is carried to them, so these reviews were not ",
      "carried to every sentence; review these again: ",
      label(match(split_named, existing$.row)), call. = FALSE
    )
  }

  # --- Rows written before paragraphs were joined ---
  # An audit written from hard-wrapped Rmd by cred before 0.11.0 holds a row
  # for each line a key sat on, and no claim_group column; every audit cred
  # writes since has one, so this runs once, on the first update. A row of
  # the new audit joined from several lines takes over the old rows whose
  # text is exactly one of those lines' old paraphrases, each old row once.
  # It carries what a person decided (a human verdict with its quote and
  # location, notes, claim_type) but not a machine verdict: that was matched
  # against a fragment, so the row is left for crd_aud_verify_all() to match
  # again.
  # A row is one of these when a line's old text holds part of its sentence
  # and no other sentence citing the key: a text the split step reads as
  # wider is not one, so a sentence whose only old line it shares with
  # another (#65) goes on to the similarity match, as before. Once a row is
  # one, every line's text must be found, shared lines included.
  joined <- vapply(seq_len(nrow(merged)), function(i) {
    length(setdiff(merged$.legacy[[i]], c(merged$paraphrase[i], merged$.wider[[i]]))) > 0L
  }, logical(1L))
  # Every joined row takes part, including one the exact join matched (the
  # same sentence was reviewed whole, on one line): that row is one of those
  # it absorbs, and what the join carried is decided again below over all of
  # them.
  # A row the split step settled takes no part.
  mig_rows <- if (migrate) setdiff(which(joined), split_rows) else integer()
  exact_row <- merged$.row[mig_rows]
  has_manual <- !is.na(existing$verified) | !is.na(existing$quote) |
    !is.na(existing$notes)
  line_row <- lapply(mig_rows, function(i) {
    rep(NA_integer_, length(merged$.legacy[[i]]))
  })
  for (i in mig_rows[!is.na(exact_row)]) {
    for (col in c(manual_cols, ".old_group")) merged[[col]][i] <- NA
  }
  # Lines are matched to old rows by exact text only: a fuzzy match here can
  # take another claim's row, and a review moved onto the wrong claim is the
  # costly error. When the only old row with a line's text was already taken,
  # it stands for the line if it is this row's own exact match; otherwise the
  # line is unfound, and its claim not covered. `seen` keeps every old row
  # with one of the row's line texts, whoever absorbed it: the verdict is
  # decided over all of them.
  seen <- lapply(mig_rows, function(i) integer())
  for (m in seq_along(mig_rows)) {
    i <- mig_rows[m]
    for (j in seq_along(line_row[[m]])) {
      l <- merged$.legacy[[i]][j]
      same_text <- which(!is.na(existing$section) & existing$section == merged$section[i] &
                           !is.na(existing$citation_key) &
                           existing$citation_key == merged$citation_key[i] &
                           !is.na(existing$paraphrase) & existing$paraphrase == l)
      seen[[m]] <- c(seen[[m]], existing$.row[same_text])
      hit <- same_text[same_claim(i)[same_text]]
      if (length(hit) > 0L) {
        line_row[[m]][j] <- existing$.row[hit[1L]]
        used <- c(used, existing$.row[hit[1L]])
      } else if (!is.na(exact_row[m]) && exact_row[m] %in% existing$.row[same_text]) {
        line_row[[m]][j] <- exact_row[m]
      }
    }
  }

  n_migrated <- 0L
  conflicts  <- character()
  for (m in seq_along(mig_rows)) {
    i <- mig_rows[m]
    found <- unique(c(exact_row[m], line_row[[m]]))
    found <- found[!is.na(found)]
    if (length(found) == 0L) next
    # A key cited on two lines of one paragraph had a row per line; they all
    # become this row, with the row the exact join found, and every column
    # takes all of them into account. The claim counts as reviewed when the
    # whole sentence matched an old row exactly, or else when every line found
    # its old row; a verdict is carried only then, and only when every
    # absorbed row holds the same human verdict.
    e <- existing[match(found, existing$.row), , drop = FALSE]
    ev <- existing$verified[match(unique(c(found, seen[[m]])), existing$.row)]
    human <- !is.na(ev) & ev %in% human_reviewed
    covered <- !is.na(exact_row[m]) || !anyNA(line_row[[m]])
    if (covered && all(human) && length(unique(ev)) == 1L) {
      merged$verified[i] <- ev[1L]
      merged$quote[i] <- .join_distinct(e$quote, " | ")
      merged$page_or_section[i] <- .join_distinct(e$page_or_section, "; ")
      # Candidates are JSON for one row's search; they do not combine.
      if ("candidate_quotes" %in% names(e) && nrow(e) == 1L) {
        merged$candidate_quotes[i] <- e$candidate_quotes
      }
    } else if (any(human)) {
      conflicts <- c(conflicts, paste0(merged$section[i], ": ", merged$citation_key[i]))
    }
    if ("notes" %in% names(e)) merged$notes[i] <- .join_distinct(e$notes, " | ")
    if ("claim_type" %in% names(e)) merged$claim_type[i] <- .riskiest_type(e$claim_type)
    merged$.old_group[i] <- c(e$.old_group[!is.na(e$.old_group)], NA_integer_)[1L]
    merged$.row[i] <- e$.row[1L]
    n_migrated <- n_migrated + 1L
  }
  if (length(conflicts) > 0L) {
    warning(
      "Rows an older cred wrote from separate lines of one paragraph had conflicting ",
      "or partial reviews, so the joined row is left unreviewed (their notes are kept): ",
      paste(conflicts, collapse = "; "), call. = FALSE
    )
  }

  # --- Fuzzy fallback for rows still unmatched ---
  # Recover manual work from an existing row with the same
  # (section, citation_key) by token similarity on the paraphrase text. Only
  # rows no join matched take part (a row joined from an older audit's lines
  # only through its lines), so an unreviewed row never inherits a
  # neighbour's review. Each scores every old row of its section and key and
  # takes its best, but only when that row holds manual work and nothing has
  # taken it: falling through to a next-best row would hand it another
  # claim's review. An old row that several rows want goes to none of them
  # and is named, since their scores do not rank them (a short sentence can
  # outscore the edited sentence that owns the review).
  #
  # Only single claims are matched (#65): an old row holding one sentence
  # that cites its key once, and a new sentence that stands alone. Which
  # claim an old paragraph row or joined row made cannot be told from its
  # words, and six review rounds each found a guess at it failing for a new
  # shape; such a row is never taken by similarity, and its review is named
  # when no join took it and its key is still cited in its section.
  single <- vapply(seq_len(nrow(existing)), function(r) {
    p <- existing$paraphrase[r]
    if (is.na(p) || is.na(existing$citation_key[r])) return(FALSE)
    fr <- .sent_frags(p)$frag
    length(fr) == 1L && .sent_cites(fr, existing$citation_key[r]) == 1L
  }, logical(1L))
  still_cited <- paste(existing$section, existing$citation_key, sep = "\r") %in%
    paste(merged$section, merged$citation_key, sep = "\r")
  n_fuzzy <- 0L
  contested <- integer()
  reached   <- integer()   # old rows some unmatched row resembled
  if (min_similarity < 1) {
    want <- data.frame(i = integer(), row = integer(), blocked = logical())
    for (i in setdiff(which(is.na(merged$.row)), mig_rows)) {
      cand <- which(single & existing$section == merged$section[i] &
                      existing$citation_key == merged$citation_key[i])
      if (length(cand) == 0L) next
      ctext <- existing$paraphrase[cand]
      free <- has_manual[cand] & !existing$.row[cand] %in% used
      # A claim with no words to score (`See [@key].`) cannot be resembled,
      # so its review is named if no row takes it.
      reached <- c(reached, existing$.row[cand[lengths(lapply(ctext, .paraphrase_tokens)) == 0L]])
      sentences <- merged$.sentence[[i]]
      tokens <- unique(unlist(lapply(sentences, .paraphrase_tokens)))
      scores <- if (length(tokens) == 0L) numeric(length(cand)) else
        vapply(ctext, .token_score, numeric(1L), tokens = tokens, USE.NAMES = FALSE)
      verbatim <- vapply(ctext, function(p) {
        any(vapply(sentences, grepl, logical(1L), x = p, fixed = TRUE))
      }, logical(1L), USE.NAMES = FALSE)
      mine <- scores >= min_similarity | verbatim
      reached <- c(reached, existing$.row[cand[mine]])
      # A sentence too short to stand alone shows its paragraph and has too
      # few words to judge by: it takes nothing, but wants every claim it
      # holds or resembles, so no other sentence is handed that claim.
      if (merged$.fell_back[i]) {
        over <- cand[mine & free]
        if (length(over) > 0L) {
          want <- rbind(want, data.frame(i = i, row = existing$.row[over], blocked = TRUE))
        }
        next
      }
      # The best claim is taken only when it alone fits best and no wider row
      # (one this pass never takes) fits as well without holding its text:
      # otherwise the sentence's own old row was that wider one, and the best
      # claim is another's. A tie takes nothing; the rows tied were
      # resembled, so they are named if no row takes them.
      if (length(tokens) == 0L) next
      top <- max(scores)
      tied <- cand[scores == top]
      best <- tied[1L]
      wide <- which(!single & existing$section == merged$section[i] &
                      existing$citation_key == merged$citation_key[i])
      rivals <- existing$paraphrase[wide]
      rivals <- rivals[vapply(rivals, .token_score, numeric(1L), tokens = tokens,
                              USE.NAMES = FALSE) >= top]
      inside <- vapply(rivals, grepl, logical(1L), pattern = existing$paraphrase[best],
                       fixed = TRUE, USE.NAMES = FALSE)
      if (top >= min_similarity && length(tied) == 1L && all(inside) &&
            free[match(best, cand)]) {
        want <- rbind(want, data.frame(i = i, row = existing$.row[best], blocked = FALSE))
      }
    }
    contested <- unique(want$row[duplicated(want$row)])
    want <- want[!want$row %in% contested & !want$blocked, , drop = FALSE]
    for (k in seq_len(nrow(want))) {
      i <- want$i[k]
      e <- existing[want$row[k], , drop = FALSE]
      for (col in c(manual_cols, ".old_group", ".row")) {
        if (col %in% names(e)) merged[[col]][i] <- e[[col]]
      }
      used <- c(used, want$row[k])
      n_fuzzy <- n_fuzzy + 1L
    }
  }
  contested <- contested[person[contested]]
  if (length(contested) > 0L) {
    warning(
      "Reviews matched by more than one edited sentence were not carried to ",
      "any of them; review these again: ", label(contested), call. = FALSE
    )
  }

  # A review no row took is named, so it can be done again: in an audit
  # written before cred 0.11.0, every one (its first update joins
  # paragraphs); one on a row holding more than one claim, while its key is
  # still cited in its section; otherwise one an edited sentence resembled
  # but could not take. One whose text is simply gone is dropped, as before.
  lost <- which(!existing$.row %in% c(used, contested) & person &
                  (migrate | existing$.row %in% reached | (!single & still_cited)))
  if (length(lost) > 0L) {
    warning(
      "Reviews not carried to any row of the updated audit; review these ",
      "again: ", label(lost), call. = FALSE
    )
  }

  merged$claim_group <- .claim_group_stable(
    merged$section, merged$paraphrase, merged$.old_group,
    max(c(0L, existing$.old_group), na.rm = TRUE)
  )
  merged$.old_group <- NULL
  merged$.row <- NULL
  merged <- merged[, !names(merged) %in% .scan_hidden, drop = FALSE]

  merged <- .reorder_cols(merged)
  readr::write_csv(merged, out_file, na = "")
  n_new <- sum(is.na(merged$verified))
  parts <- paste0(nrow(merged), " rows (", n_new, " new/unverified")
  if (n_fuzzy > 0L) parts <- paste0(parts, ", ", n_fuzzy, " fuzzy-matched")
  if (length(split_rows) > 0L) {
    parts <- paste0(parts, ", ", length(split_rows),
                    " split from rows that held several sentences")
  }
  if (n_migrated > 0L) {
    parts <- paste0(parts, ", ", n_migrated,
                    " carried from paraphrases written before paragraphs were joined")
  }
  message("Updated ", out_file, " \u2014 ", parts, ")")
  invisible(merged)
}

#' Auto-score citation rows by hallucination risk
#'
#' Populates the `claim_type` column where it is blank, based on simple
#' heuristics applied to the `paraphrase` text:
#'
#' - `"statistic"` — contains a number, percentage, or 4-digit year
#'   (highest hallucination risk — verify these first).
#' - `"finding"` — contains words like "documented", "found", "showed",
#'   "demonstrated", "confirmed".
#' - `"context"` — everything else (lowest risk).
#'
#' Existing non-blank `claim_type` values are never overwritten.
#'
#' @param audit `data.frame` with at least `paraphrase` and `claim_type`
#'   columns, as produced by [crd_aud_write()].
#' @param statistic_extra `character(1)` optional additional regex pattern
#'   ORed into the statistic detector. Use this to flag domain-specific terms
#'   as statistics — e.g. `"chinook|sockeye|coho"` for salmonid reports, or
#'   `"glucose|insulin"` for medical papers. Default `NULL` (no extras).
#' @return The input `audit` with `claim_type` filled for blank rows.
#' @export
#' @examples
#' d <- data.frame(
#'   paraphrase = c("Embeddedness exceeded 25% at 38% of sites.",
#'                  "The study demonstrated reduced survival.",
#'                  "See also the watershed context."),
#'   claim_type = NA_character_
#' )
#' crd_aud_scr_risk(d)
#'
#' # Flag species names as statistics for a salmonid report
#' crd_aud_scr_risk(d, statistic_extra = "chinook|sockeye|coho|pink|chum")
crd_aud_scr_risk <- function(audit, statistic_extra = NULL) {
  chk::chk_data(audit)
  chk::check_names(audit, c("paraphrase", "claim_type"))
  if (!is.null(statistic_extra)) chk::chk_string(statistic_extra)

  blank <- is.na(audit$claim_type) | audit$claim_type == ""
  p <- audit$paraphrase

  base_stat_pat <- "[0-9]+|%|\\b(19|20)[0-9]{2}\\b"
  statistic_pat <- if (!is.null(statistic_extra)) {
    paste0(base_stat_pat, "|", statistic_extra)
  } else {
    base_stat_pat
  }
  finding_pat <- "\\b(document|found|show|demonstrat|confirm|report|estimat|measur)\\w*\\b"

  audit$claim_type[blank & grepl(statistic_pat, p, ignore.case = TRUE)] <- "statistic"
  blank2 <- is.na(audit$claim_type) | audit$claim_type == ""
  audit$claim_type[blank2 & grepl(finding_pat, p, ignore.case = TRUE)] <- "finding"
  blank3 <- is.na(audit$claim_type) | audit$claim_type == ""
  audit$claim_type[blank3] <- "context"

  audit
}

#' Verify all citation keys in an audit CSV against their source documents
#'
#' Convenience wrapper around [crd_zot_src_lookup()] and [crd_aud_fill_src()].
#' For each citation key in the audit CSV that has a resolvable Zotero
#' attachment, loads the source document once and fills `quote`,
#' `page_or_section`, and `verified` columns for all matching rows.
#'
#' Keys with no Zotero attachment are skipped with a warning. Keys already
#' fully verified are skipped unless `overwrite_verified = TRUE`.
#'
#' @param audit_file `character(1)` path to the audit CSV.
#' @param sources `data.frame` as returned by [crd_zot_src_lookup()], with
#'   columns `citation_key`, `src_path`, `src_type`. If `NULL` (default),
#'   all unique keys in `audit_file` are looked up automatically via
#'   [crd_zot_src_lookup()].
#' @param zotero_dir `character(1)` Zotero data directory, passed to
#'   [crd_zot_src_lookup()] when `sources` is `NULL`. Default `"~/Zotero"`.
#' @param library The Zotero library citation keys resolve in, passed to
#'   [crd_zot_src_lookup()] when `sources` is `NULL`; see there. Default
#'   `getOption("cred.zotero_library")`.
#' @param min_score `numeric(1)` passed to [crd_aud_fill_src()].
#'   Default `0.2`.
#' @param overwrite_verified `logical(1)` passed to [crd_aud_fill_src()].
#'   Default `FALSE`.
#' @return Invisibly returns the final audit [tibble][tibble::tibble].
#' @export
#' @examples
#' \dontrun{
#' crd_aud_verify_all("background/citation_audit.csv")
#' }
crd_aud_verify_all <- function(
    audit_file,
    sources            = NULL,
    zotero_dir         = "~/Zotero",
    min_score          = 0.2,
    overwrite_verified = FALSE,
    library            = getOption("cred.zotero_library")) {

  chk::chk_file(audit_file)
  chk::chk_string(zotero_dir)
  chk::chk_number(min_score)
  chk::chk_flag(overwrite_verified)

  audit <- readr::read_csv(audit_file, show_col_types = FALSE)
  all_keys <- unique(audit$citation_key[!is.na(audit$citation_key)])

  if (is.null(sources)) {
    message("Looking up ", length(all_keys), " citation keys in Zotero ...")
    sources <- crd_zot_src_lookup(all_keys, zotero_dir = zotero_dir, library = library)
  } else {
    chk::chk_data(sources)
    chk::check_names(sources, c("citation_key", "src_path", "src_type"))
  }

  if (nrow(sources) == 0L) {
    message("No sources resolved -- nothing to do.")
    return(invisible(audit))
  }

  for (i in seq_len(nrow(sources))) {
    key      <- sources$citation_key[i]
    path     <- sources$src_path[i]
    src_type <- sources$src_type[i]

    message(sprintf("[%d/%d] Loading source for %s (%s) ...",
                    i, nrow(sources), key, src_type))

    src <- tryCatch(
      if (src_type == "docx") crd_docx_ext_txt(path) else crd_pdf_ext_txt(path),
      error = function(e) {
        warning("Failed to load source for ", key, ": ", conditionMessage(e))
        NULL
      }
    )
    if (is.null(src)) next

    crd_aud_fill_src(
      audit_file         = audit_file,
      src                = src,
      citation_key       = key,
      min_score          = min_score,
      overwrite_verified = overwrite_verified
    )
  }

  invisible(readr::read_csv(audit_file, show_col_types = FALSE))
}

#' Fill audit CSV quote and location columns from a source document
#'
#' For each unverified row matching `citation_key`, searches `src` (a tibble
#' from [crd_docx_ext_txt()] or [crd_pdf_ext_txt()]) for the best-matching
#' passage using the `paraphrase` column as the query. Fills:
#' - `quote` — best-matching passage text
#' - `page_or_section` — `doc_index` (docx) or `page` (pdf) of the match
#' - `verified` — `"auto"` when a match meets `min_score`; `"no_match"` otherwise
#'
#' Rows where `verified` is already non-blank are skipped unless
#' `overwrite_verified = TRUE`. The updated CSV is written back to `audit_file`.
#'
#' @param audit_file `character(1)` path to the audit CSV produced by
#'   [crd_aud_write()].
#' @param src `data.frame` as returned by [crd_docx_ext_txt()] or
#'   [crd_pdf_ext_txt()]. Source type is inferred from column names
#'   (`doc_index` = docx, `page` = pdf).
#' @param citation_key `character(1)` citation key to process. Rows whose
#'   `citation_key` column equals this value are searched.
#' @param n_results `integer(1)` number of top passages to return per row.
#'   The top-scoring passage is written to `quote`; all candidates are stored
#'   as JSON in `candidate_quotes`. Default `3L`.
#' @param min_score `numeric(1)` minimum token-match score to accept as a
#'   match. Default `0.2`.
#' @param overwrite_verified `logical(1)` if `TRUE`, re-fill rows even if
#'   `verified` is already set. Default `FALSE`.
#' @return Invisibly returns the updated audit [tibble][tibble::tibble].
#' @export
#' @examples
#' \dontrun{
#' doc <- crd_docx_ext_txt("background/price_etal2026.docx")
#' crd_aud_fill_src("background/citation_audit.csv", doc,
#'                  citation_key = "price_etal2026rebuildinggiis")
#' }
crd_aud_fill_src <- function(
    audit_file,
    src,
    citation_key,
    n_results           = 3L,
    min_score           = 0.2,
    overwrite_verified  = FALSE) {

  chk::chk_file(audit_file)
  chk::chk_data(src)
  chk::chk_string(citation_key)
  chk::chk_whole_number(n_results)
  chk::chk_number(min_score)
  chk::chk_flag(overwrite_verified)

  # Detect source type
  if ("doc_index" %in% names(src)) {
    src_type <- "docx"
    loc_col  <- "doc_index"
  } else if ("page" %in% names(src)) {
    src_type <- "pdf"
    loc_col  <- "page"
  } else {
    stop("`src` must have a `doc_index` (docx) or `page` (pdf) column.")
  }

  audit <- readr::read_csv(audit_file, show_col_types = FALSE)

  # Ensure candidate_quotes column exists
  if (!"candidate_quotes" %in% names(audit)) {
    audit$candidate_quotes <- NA_character_
  }

  # Human-reviewed statuses are never overwritten regardless of overwrite_verified
  human_reviewed <- c("yes", "no", "corrected", "context")
  target_rows <- audit$citation_key == citation_key & !is.na(audit$citation_key) &
    !(audit$verified %in% human_reviewed)
  if (!overwrite_verified) {
    already_machine <- !is.na(audit$verified) & audit$verified != "" &
      !(audit$verified %in% human_reviewed)
    target_rows <- target_rows & !already_machine
  }

  n_target <- sum(target_rows)
  if (n_target == 0L) {
    message("No unverified rows found for citation_key = ", citation_key)
    return(invisible(audit))
  }

  message("Filling ", n_target, " rows for ", citation_key, " ...")

  text_col <- if (src_type == "docx") "text" else "passage"
  idx <- which(target_rows)
  for (i in idx) {
    para <- audit$paraphrase[i]
    if (is.na(para) || para == "") {
      audit$verified[i] <- "no_match"
      next
    }

    res <- if (src_type == "docx") {
      crd_docx_srch_clm(src, para, n_results = n_results, min_score = min_score)
    } else {
      crd_pdf_srch_clm(src, para, n_results = n_results, min_score = min_score)
    }

    if (nrow(res) == 0L) {
      audit$verified[i]        <- "no_match"
    } else {
      audit$quote[i]           <- res[[text_col]][1L]
      audit$page_or_section[i] <- as.character(res[[loc_col]][1L])
      audit$verified[i]        <- "auto"

      # Store all candidates as JSON
      candidates <- data.frame(
        rank     = seq_len(nrow(res)),
        score    = round(res$score, 3),
        location = as.character(res[[loc_col]]),
        text     = res[[text_col]],
        stringsAsFactors = FALSE
      )
      audit$candidate_quotes[i] <- jsonlite::toJSON(candidates, auto_unbox = TRUE)
    }
  }

  audit <- .reorder_cols(audit)
  readr::write_csv(audit, audit_file, na = "")
  n_filled   <- sum(audit$verified[idx] == "auto",   na.rm = TRUE)
  n_nomatch  <- sum(audit$verified[idx] == "no_match", na.rm = TRUE)
  message("Done -- ", n_filled, " filled, ", n_nomatch, " no_match")
  invisible(audit)
}

#' Summarise an audit CSV by verification status
#'
#' Prints a three-part snapshot to the console:
#' 1. Overall row counts by `verified` status.
#' 2. Sources with `NA` status (no Zotero attachment) ranked by claim count —
#'    your PDF attachment priority list.
#' 3. Sources with `"no_match"` status (attachment exists but paraphrase did
#'    not match) ranked by claim count.
#'
#' @param audit_file `character(1)` path to the audit CSV produced by
#'   [crd_aud_write()].
#' @return Invisibly returns a named list with tibbles `status`,
#'   `na_sources`, and `no_match_sources`.
#' @export
#' @examples
#' \dontrun{
#' crd_aud_summary("background/citation_audit.csv")
#' }
crd_aud_summary <- function(audit_file) {
  chk::chk_file(audit_file)

  d <- readr::read_csv(audit_file, show_col_types = FALSE)

  status_counts <- d |>
    dplyr::mutate(status = ifelse(is.na(.data$verified), "(NA)", .data$verified)) |>
    dplyr::count(.data$status) |>
    dplyr::arrange(dplyr::desc(.data$n))

  na_sources <- d |>
    dplyr::filter(is.na(.data$verified)) |>
    dplyr::count(.data$citation_key, sort = TRUE)

  no_match_sources <- d |>
    dplyr::filter(!is.na(.data$verified), .data$verified == "no_match") |>
    dplyr::count(.data$citation_key, sort = TRUE)

  cat("=== Citation Audit Summary ===\n")
  cat("File:", audit_file, "\n")
  cat("Total rows:", nrow(d), "\n\n")

  cat("-- Status breakdown --\n")
  print(status_counts, n = Inf)

  cat("\n-- NA sources (no Zotero attachment) ranked by claim count --\n")
  cat("   Attach PDFs for these to unlock auto-verification.\n")
  if (nrow(na_sources) == 0L) {
    cat("  (none)\n")
  } else {
    print(na_sources, n = Inf)
  }

  cat("\n-- no_match sources ranked by claim count --\n")
  cat("   Attachment found but paraphrase did not score above threshold.\n")
  if (nrow(no_match_sources) == 0L) {
    cat("  (none)\n")
  } else {
    print(no_match_sources, n = Inf)
  }

  invisible(list(
    status           = status_counts,
    na_sources       = na_sources,
    no_match_sources = no_match_sources
  ))
}

#' Evaluate inline R expressions in audit paraphrases
#'
#' Paraphrases extracted from Rmd source often contain unevaluated inline R
#' expressions such as `` `r format(optimum_morice, big.mark = ",")` ``.
#' These make paraphrase vs quote comparison difficult in the review app, and
#' prevent [crd_aud_score()] from detecting numeric mismatches.
#'
#' `crd_aud_eval_inline()` evaluates each expression in `env` and stores the
#' result in a `paraphrase_eval` column. On evaluation failure the expression
#' is left as-is and a warning is issued. `paraphrase` is never modified —
#' `paraphrase_eval` is display-only.
#'
#' @param audit_file `character(1)` path to the audit CSV.
#' @param env `environment` in which to evaluate inline R expressions.
#'   Default `parent.frame()` — call from a session where project variables
#'   are defined and they will be found automatically.
#' @param overwrite `logical(1)` if `TRUE`, re-evaluate rows that already have
#'   `paraphrase_eval`. Default `FALSE`.
#' @return The updated audit data frame, invisibly. Writes to `audit_file`.
#' @export
#' @examples
#' \dontrun{
#' # In a session where project variables are loaded:
#' optimum_morice <- 18175
#' crd_aud_eval_inline("background/citation_audit.csv")
#' }
crd_aud_eval_inline <- function(audit_file,
                                env       = parent.frame(),
                                overwrite = FALSE) {
  chk::chk_file(audit_file)
  chk::chk_flag(overwrite)

  d <- readr::read_csv(audit_file, show_col_types = FALSE)

  if (!"paraphrase_eval" %in% names(d)) {
    d$paraphrase_eval <- NA_character_
  }

  needs_eval <- is.na(d$paraphrase_eval) | overwrite
  needs_eval <- needs_eval & stringr::str_detect(
    d$paraphrase, stringr::fixed("`r ")
  )
  needs_eval[is.na(d$paraphrase)] <- FALSE

  n_target <- sum(needs_eval, na.rm = TRUE)
  if (n_target == 0L) {
    message("No rows with inline R expressions to evaluate.")
    return(invisible(d))
  }

  eval_one <- function(text) {
    if (is.na(text) || !stringr::str_detect(text, stringr::fixed("`r "))) return(text)
    spans <- stringr::str_extract_all(text, "`r [^`]+`")[[1]]
    for (span in spans) {
      expr <- stringr::str_remove_all(span, "^`r |`$")
      val  <- tryCatch(
        as.character(eval(parse(text = expr), envir = env)),
        error = function(e) {
          warning("Could not evaluate: ", expr, " -- ", conditionMessage(e),
                  call. = FALSE)
          span
        }
      )
      text <- stringr::str_replace_all(text, stringr::fixed(span), val)
    }
    text
  }

  d$paraphrase_eval[needs_eval] <- vapply(
    d$paraphrase[needs_eval], eval_one, character(1L)
  )

  # Rows without inline R get paraphrase_eval = paraphrase
  no_inline <- !stringr::str_detect(d$paraphrase, stringr::fixed("`r ")) & is.na(d$paraphrase_eval)
  no_inline[is.na(d$paraphrase)] <- FALSE
  d$paraphrase_eval[no_inline] <- d$paraphrase[no_inline]

  n_ok   <- sum(needs_eval & !stringr::str_detect(d$paraphrase_eval, stringr::fixed("`r ")), na.rm = TRUE)
  n_fail <- n_target - n_ok
  message(
    "Evaluated inline R in ", n_ok, " row(s)",
    if (n_fail > 0L) paste0(" (", n_fail, " expression(s) could not be resolved)") else ""
  )

  d <- .reorder_cols(d)
  readr::write_csv(d, audit_file, na = "")
  invisible(d)
}

# ---------------------------------------------------------------------------

#' Score audit rows by review priority
#'
#' Adds `review_score` (1--6) and `review_flag` columns to the audit CSV.
#' Lower scores indicate higher review priority (more likely hallucinated or
#' unsupported). Rows already scored are skipped unless `overwrite = TRUE`.
#'
#' If `paraphrase_eval` is not yet populated and paraphrases contain inline R
#' expressions, [crd_aud_eval_inline()] is called automatically with `env`.
#'
#' @section Score meanings:
#' \describe{
#'   \item{1}{`no_match` whose abstract does not fit or was not checked, or
#'     `auto` with numeric claim absent from quote}
#'   \item{2}{`NA` (no source), `no_match` whose abstract fits
#'     (`abstract_check = "ok"`, see [crd_aud_verify_abstract()]), abstract
#'     with numeric claim, auto with no quote, or very weak prose overlap}
#'   \item{3}{`abstract_match` qualitative, weak prose overlap, or no tokens}
#'   \item{4}{`auto` numeric partial match or moderate prose overlap}
#'   \item{5}{`auto` strong numeric + prose match}
#'   \item{6}{Human-reviewed (`yes`, `no`, `corrected`, `context`)}
#' }
#'
#' @section Group flag:
#' A sentence citing several sources is one claim (its rows share a
#' `claim_group`, see [crd_aud_write()]). `group_flag` says whether its
#' sources all support it, and is written on every row of a claim citing two
#' or more sources:
#' \describe{
#'   \item{`all_matched`}{every source matched}
#'   \item{`mixed`}{some sources matched and some did not: the claim may be
#'     attributed to the wrong source}
#'   \item{`none_matched`}{no source matched}
#' }
#' A row counts as matched when `verified` is `auto`, `abstract_match`, `yes`
#' or `corrected`, and as not matched when it is `no_match`, `no` or `NA`. A
#' `context` row is left out of the count. A single-source claim, or one with
#' no row left to count, is blank. The flag follows the claim's verdicts, so
#' it is written afresh on every run, including one with no rows to score.
#'
#' @param audit_file `character(1)` path to the audit CSV.
#' @param env `environment` in which to evaluate inline R expressions,
#'   passed to [crd_aud_eval_inline()] when needed. Default
#'   `parent.frame()`.
#' @param ignore_years `logical(1)` if `TRUE` (default), exclude standalone
#'   4-digit years (1900--2099) from numeric claim detection. Years like
#'   "since 2020" are date references, not statistics.
#' @param overwrite `logical(1)` if `TRUE`, rescore rows that already have
#'   `review_score`. Default `FALSE`. `group_flag` is written afresh on every
#'   run either way.
#' @return The updated audit data frame, invisibly. Writes to `audit_file`.
#' @export
#' @examples
#' \dontrun{
#' # After verify_all and verify_abstract:
#' crd_aud_score("background/citation_audit.csv")
#'
#' # With project variables for inline R evaluation:
#' optimum_morice <- 18175
#' crd_aud_score("background/citation_audit.csv")
#' }
crd_aud_score <- function(audit_file,
                          env          = parent.frame(),
                          ignore_years = TRUE,
                          overwrite    = FALSE) {
  chk::chk_file(audit_file)
  chk::chk_flag(ignore_years)
  chk::chk_flag(overwrite)

  d <- readr::read_csv(audit_file, show_col_types = FALSE)

  # Ensure paraphrase_eval is populated when inline R is present
  has_eval <- "paraphrase_eval" %in% names(d) &&
    any(!is.na(d$paraphrase_eval))
  has_inline_r <- any(
    stringr::str_detect(d$paraphrase, "`r "),
    na.rm = TRUE
  )

  if (!has_eval && has_inline_r) {
    message("Evaluating inline R expressions ...")
    d <- crd_aud_eval_inline(audit_file, env = env)
  }

  # Use paraphrase_eval if available, fall back to paraphrase
  para_col <- if ("paraphrase_eval" %in% names(d)) {
    dplyr::coalesce(d$paraphrase_eval, d$paraphrase)
  } else {
    d$paraphrase
  }

  if (!"review_score" %in% names(d)) {
    d$review_score <- NA_integer_
    d$review_flag  <- NA_character_
  }

  # The group flag follows the verdicts of a claim's rows, so it is read
  # again on every run, whatever `overwrite` says
  old_flag <- if ("group_flag" %in% names(d)) as.character(d$group_flag) else NULL
  d$group_flag <- .group_flag(.audit_claims(d), d$verified)
  flag_moved <- is.null(old_flag) || !all(.same_value(old_flag, d$group_flag))

  needs_score <- is.na(d$review_score) | overwrite
  n_target <- sum(needs_score, na.rm = TRUE)

  if (n_target == 0L) {
    if (flag_moved) {
      readr::write_csv(.reorder_cols(d), audit_file, na = "")
      message("No rows to score; group_flag updated.")
    } else {
      message("No rows to score.")
    }
    return(invisible(.reorder_cols(d)))
  }

  abstract_check <- if ("abstract_check" %in% names(d)) {
    as.character(d$abstract_check)
  } else {
    rep(NA_character_, nrow(d))
  }

  for (i in which(needs_score)) {
    result <- .score_row(
      verified       = d$verified[i],
      paraphrase     = para_col[i],
      quote_text     = d$quote[i],
      ignore_years   = ignore_years,
      abstract_check = abstract_check[i]
    )
    d$review_score[i] <- result$score
    d$review_flag[i]  <- result$flag
  }

  d <- .reorder_cols(d)
  readr::write_csv(d, audit_file, na = "")

  score_tbl <- table(d$review_score[needs_score])
  message(
    "Scored ", n_target, " rows: ",
    paste(names(score_tbl), score_tbl, sep = "=", collapse = ", ")
  )

  invisible(d)
}

# --- scoring internals ------------------------------------------------------

#' Score a single audit row
#' @noRd
.score_row <- function(verified, paraphrase, quote_text, ignore_years = TRUE,
                       abstract_check = NA_character_) {
  human <- c("yes", "no", "corrected", "context")

  if (!is.na(verified) && verified %in% human)
    return(list(score = 6L, flag = "human_reviewed"))

  if (is.na(verified))
    return(list(score = 2L, flag = "no_source"))

  if (verified == "no_match") {
    if (!is.na(abstract_check) && abstract_check == "ok")
      return(list(score = 2L, flag = "no_match_abstract_ok"))
    if (!is.na(abstract_check) && abstract_check == "fail")
      return(list(score = 1L, flag = "no_match_abstract_fail"))
    return(list(score = 1L, flag = "no_match_found"))
  }

  if (verified == "abstract_match") {
    p_nums <- .score_claim_nums(paraphrase, ignore_years)
    if (length(p_nums) > 0L)
      return(list(score = 2L, flag = "abstract_only_numeric_claim"))
    return(list(score = 3L, flag = "abstract_only_qualitative"))
  }

  if (verified == "auto") {
    if (is.na(quote_text) || quote_text == "")
      return(list(score = 2L, flag = "auto_no_quote"))

    p_nums <- .score_claim_nums(paraphrase, ignore_years)
    q_nums <- .score_num_tokens(quote_text)

    if (length(p_nums) > 0L) {
      matched <- sum(p_nums %in% q_nums)
      frac    <- matched / length(p_nums)

      if (frac == 0) {
        return(list(
          score = 1L,
          flag  = paste0("num_mismatch(", paste(p_nums, collapse = ","), ")")
        ))
      }
      if (frac < 0.5) {
        return(list(
          score = 2L,
          flag  = paste0("num_partial(", matched, "/", length(p_nums), ")")
        ))
      }
      # Full or majority numeric match — check prose reinforcement
      p_words <- .score_word_tokens(paraphrase)
      q_words <- .score_word_tokens(quote_text)
      if (length(p_words) > 0L &&
            sum(p_words %in% q_words) / length(p_words) >= 0.3)
        return(list(score = 5L, flag = "num_match_strong"))
      return(list(score = 4L, flag = "num_match"))
    }

    # Qualitative: word overlap only
    p_words <- .score_word_tokens(paraphrase)
    q_words <- .score_word_tokens(quote_text)
    if (length(p_words) == 0L) return(list(score = 3L, flag = "no_tokens"))
    overlap <- sum(p_words %in% q_words) / length(p_words)

    if (overlap >= 0.4)  return(list(score = 5L, flag = "prose_strong"))
    if (overlap >= 0.25) return(list(score = 4L, flag = "prose_moderate"))
    if (overlap >= 0.1)  return(list(score = 3L, flag = "prose_weak"))
    return(list(score = 2L, flag = "prose_very_weak"))
  }

  list(score = 3L, flag = "unknown")
}

#' Extract numeric tokens from text
#' @noRd
.score_num_tokens <- function(text) {
  if (is.na(text) || text == "") return(character(0L))
  stringr::str_extract_all(text, "[0-9]+(?:[.,][0-9]+)*")[[1L]]
}

#' Extract word tokens (>= 4 chars) from text, stripping citekeys and R inline
#' @noRd
.score_word_tokens <- function(text) {
  if (is.na(text) || text == "") return(character(0L))
  clean <- stringr::str_remove_all(text, "`r[^`]*`")
  clean <- stringr::str_remove_all(clean, "@[A-Za-z][A-Za-z0-9_:./-]+")
  clean <- stringr::str_remove_all(clean, "\\\\@ref\\([^)]*\\)")
  stringr::str_extract_all(tolower(clean), "[a-z]{4,}")[[1L]]
}

#' Extract numeric tokens that represent claims (not years)
#' @noRd
.score_claim_nums <- function(text, ignore_years = TRUE) {
  toks <- .score_num_tokens(text)
  if (ignore_years) {
    toks <- toks[!grepl("^(19|20)[0-9]{2}$", toks)]
  }
  toks
}

# ---------------------------------------------------------------------------

#' Check audit rows against their Zotero abstracts
#'
#' For rows where `verified` is `NA` (no source file attached in Zotero),
#' queries the local Zotero database for the abstract of each cited item and
#' scores it against the `paraphrase` using token overlap. Rows that score at
#' or above `min_score` receive `verified = "abstract_match"` and the abstract
#' text as their `quote`.
#'
#' Rows where `verified` is `"no_match"` (a source file was searched and no
#' passage scored above threshold) are checked against the abstract too, but
#' keep their verdict: the result goes in an `abstract_check` column, `"ok"`
#' when the abstract scores at or above `min_score`, `"fail"` when it does
#' not, and `"no_abstract"` when Zotero holds none. `NA` means not checked
#' (including a key left unresolved). [crd_aud_score()] scores a `no_match`
#' row whose abstract fits as less suspect than one whose abstract does not.
#' The column means something only on a `no_match` row; scoring ignores it
#' elsewhere. Each row this function changes has its `review_score` and
#' `review_flag` cleared, so the next [crd_aud_score()] scores it afresh.
#'
#' Abstract matching confirms the citation is plausibly in the right domain
#' but cannot verify a specific quote from the body of the paper. A hit means
#' the cited source covers the general topic of the claim; a miss does not
#' mean the citation is wrong — the claim may simply not appear in the abstract.
#'
#' @param audit_file `character(1)` path to the audit CSV.
#' @param zotero_dir `character(1)` path to the Zotero data directory.
#'   Default `"~/Zotero"`.
#' @param min_score `numeric(1)` token overlap threshold. Default `0.2`.
#' @param overwrite_verified `logical(1)` if `TRUE`, reprocess existing
#'   `"abstract_match"` rows and re-check `no_match` rows that already have an
#'   `abstract_check`. Never overwrites human-reviewed rows
#'   (`yes`, `no`, `corrected`, `context`). Default `FALSE`.
#' @param check_no_match `logical(1)` if `TRUE` (default), also check
#'   `no_match` rows and write `abstract_check`. `FALSE` touches `NA` rows
#'   only, as before cred 0.11.0.
#' @param library The Zotero library citation keys resolve in, passed to
#'   [crd_zot_abstract_lookup()]; see [crd_zot_src_lookup()]. A key found in
#'   more than one library is warned about and left `NA`. Default
#'   `getOption("cred.zotero_library")`.
#' @return The updated audit data frame, invisibly. Writes to `audit_file`.
#' @export
#' @examples
#' \dontrun{
#' crd_aud_verify_abstract("background/citation_audit.csv")
#' }
crd_aud_verify_abstract <- function(audit_file,
                                    zotero_dir        = "~/Zotero",
                                    min_score         = 0.2,
                                    overwrite_verified = FALSE,
                                    library           = getOption("cred.zotero_library"),
                                    check_no_match    = TRUE) {
  chk::chk_file(audit_file)
  chk::chk_string(zotero_dir)
  chk::chk_number(min_score)
  chk::chk_flag(overwrite_verified)
  chk::chk_flag(check_no_match)

  audit <- readr::read_csv(audit_file, show_col_types = FALSE)

  human_reviewed <- c("yes", "no", "corrected", "context")

  target_rows <- (is.na(audit$verified) |
    (overwrite_verified & !is.na(audit$verified) & audit$verified == "abstract_match")) &
    !(audit$verified %in% human_reviewed | is.na(audit$citation_key))

  nomatch_rows <- rep(FALSE, nrow(audit))
  if (check_no_match) {
    audit$abstract_check <- if ("abstract_check" %in% names(audit)) {
      as.character(audit$abstract_check)
    } else {
      rep(NA_character_, nrow(audit))
    }
    nomatch_rows <- !is.na(audit$verified) & audit$verified == "no_match" &
      !is.na(audit$citation_key) &
      (is.na(audit$abstract_check) | overwrite_verified)
  }

  if (!any(target_rows, na.rm = TRUE) && !any(nomatch_rows)) {
    message("No NA or no_match rows to process.")
    return(invisible(audit))
  }

  target_keys <- unique(audit$citation_key[target_rows | nomatch_rows])
  # Only "no abstract" is expected noise here; a key that matched more than
  # one item, or another library, is something the caller has to hear about.
  abstracts   <- suppressWarnings(
    crd_zot_abstract_lookup(target_keys, zotero_dir = zotero_dir, library = library),
    classes = "cred_zot_no_abstract"
  )

  n_matched    <- 0L
  n_no_abstract <- 0L
  n_checked_ok   <- 0L
  n_checked_fail <- 0L
  # Rows whose verdict or abstract check this call changes; their review
  # score no longer describes them.
  before_v  <- audit$verified
  before_ac <- if (check_no_match) audit$abstract_check else NULL
  # Unresolved is not "no abstract": the item may well have one, and the
  # warning above says why it was not read.
  unresolved   <- intersect(target_keys, attr(abstracts, "unresolved"))

  for (key in setdiff(target_keys, unresolved)) {
    abs_row <- abstracts[abstracts$citation_key == key, , drop = FALSE]
    key_nomatch <- which(nomatch_rows & audit$citation_key == key)
    if (nrow(abs_row) == 0L || is.na(abs_row$abstract)) {
      n_no_abstract <- n_no_abstract + 1L
      if (check_no_match) audit$abstract_check[key_nomatch] <- "no_abstract"
      next
    }
    abstract_text <- abs_row$abstract

    for (i in key_nomatch) {
      tokens <- .paraphrase_tokens(audit$paraphrase[i])
      if (length(tokens) == 0L) next
      ok <- .token_score(abstract_text, tokens) >= min_score
      audit$abstract_check[i] <- if (ok) "ok" else "fail"
      if (ok) n_checked_ok <- n_checked_ok + 1L else n_checked_fail <- n_checked_fail + 1L
    }

    row_idx <- which(target_rows & !is.na(audit$citation_key) &
                       audit$citation_key == key)
    for (i in row_idx) {
      tokens <- .paraphrase_tokens(audit$paraphrase[i])
      if (length(tokens) == 0L) next
      score <- .token_score(abstract_text, tokens)
      if (score >= min_score) {
        audit$quote[i]           <- abstract_text
        audit$page_or_section[i] <- "abstract"
        audit$verified[i]        <- "abstract_match"
        n_matched <- n_matched + 1L
      }
    }
  }

  changed <- !.same_value(audit$verified, before_v)
  if (check_no_match) changed <- changed | !.same_value(audit$abstract_check, before_ac)
  if ("review_score" %in% names(audit)) audit$review_score[changed] <- NA
  if ("review_flag" %in% names(audit)) audit$review_flag[changed] <- NA

  audit <- .reorder_cols(audit)
  readr::write_csv(audit, audit_file, na = "")
  message(
    "Abstract matching: ", n_matched, " matched, ",
    if (check_no_match) {
      paste0(n_checked_ok, " no_match rows fit their abstract, ",
             n_checked_fail, " do not, ")
    },
    n_no_abstract, " keys with no abstract in Zotero",
    if (length(unresolved) > 0L) {
      paste0(", ", length(unresolved), " keys unresolved (see warning)")
    },
    "."
  )

  invisible(audit)
}

#' Format an audit CSV as a readable Excel workbook
#'
#' Writes a `.xlsx` version of the audit CSV with formatting optimised for
#' manual review: fixed row height (so rows don't expand to full paragraph
#' height), wide columns for `paraphrase` and `quote`, frozen header row,
#' auto-filter, and colour-coded `verified` status cells.
#'
#' Open the `.xlsx` in Excel or Numbers. Click any `paraphrase` or `quote`
#' cell to read the full text in the formula bar. Set `verified` to
#' `yes` / `no` / `corrected` directly in the workbook, then save and
#' re-import edits to the CSV manually, or continue editing the CSV directly.
#'
#' @param audit_file `character(1)` path to the audit CSV produced by
#'   [crd_aud_write()].
#' @param out_file `character(1)` output `.xlsx` path. Default replaces
#'   the `.csv` extension with `.xlsx` in the same directory.
#' @return Invisibly returns `out_file`.
#' @export
#' @examples
#' \dontrun{
#' crd_aud_fmt_xlsx("background/citation_audit.csv")
#' }
crd_aud_fmt_xlsx <- function(audit_file, out_file = NULL) {
  chk::chk_file(audit_file)

  if (!requireNamespace("openxlsx", quietly = TRUE)) {
    stop("Package 'openxlsx' is required. Install with: pak::pak('openxlsx')")
  }

  if (is.null(out_file)) {
    out_file <- sub("\\.csv$", ".xlsx", audit_file)
  }

  d <- readr::read_csv(audit_file, show_col_types = FALSE)

  wb <- openxlsx::createWorkbook()
  openxlsx::addWorksheet(wb, "citation_audit")

  # --- column widths (Excel units ≈ chars) ---
  col_widths <- c(
    section         = 14,
    citation_key    = 28,
    paraphrase      = 52,
    quote           = 52,
    claim_type      = 12,
    page_or_section = 14,
    verified        = 11,
    notes           = 30,
    row_id      =  9
  )
  # Apply in column order of d
  widths <- vapply(names(d), function(n) {
    if (n %in% names(col_widths)) col_widths[[n]] else 14
  }, numeric(1))
  openxlsx::setColWidths(wb, 1, cols = seq_along(d), widths = widths)

  # --- styles ---
  header_style <- openxlsx::createStyle(
    fontName   = "Aptos Narrow",
    fontSize   = 11,
    fontColour = "white",
    fgFill     = "#1a1a1a",
    halign     = "left",
    textDecoration = "bold",
    wrapText   = TRUE
  )
  wrap_style <- openxlsx::createStyle(
    fontName = "Aptos Narrow",
    fontSize = 10,
    wrapText = TRUE,
    valign   = "top"
  )
  # verified colour map
  status_colours <- c(
    "auto"      = "#FFF2CC",  # yellow  — awaiting review
    "yes"       = "#D9EAD3",  # green   — confirmed
    "no"        = "#F4CCCC",  # red     — not supported
    "corrected" = "#FCE5CD",  # orange  — fixed in Rmd
    "no_match"  = "#E2EFDA",  # light green — no match found
    "context"   = "#CFE2F3"   # blue    — context citation
  )

  # --- write data ---
  openxlsx::writeData(wb, 1, d, headerStyle = header_style)

  # body wrap style for all cells
  openxlsx::addStyle(wb, 1, wrap_style,
    rows = seq(2, nrow(d) + 1), cols = seq_along(d), gridExpand = TRUE
  )

  # colour verified column
  verified_col <- which(names(d) == "verified")
  for (status in names(status_colours)) {
    rows_match <- which(d$verified == status) + 1L  # +1 for header
    if (length(rows_match) == 0L) next
    cell_style <- openxlsx::createStyle(
      fontName = "Aptos Narrow",
      fontSize = 10,
      fgFill   = status_colours[[status]],
      wrapText = TRUE,
      valign   = "top"
    )
    openxlsx::addStyle(wb, 1, cell_style,
      rows = rows_match, cols = verified_col, gridExpand = FALSE
    )
  }

  # --- fixed row height (prevents auto-expand to paragraph height) ---
  # Header taller; data rows fixed at 42pt — readable without being huge
  openxlsx::setRowHeights(wb, 1, rows = 1L, heights = 22)
  openxlsx::setRowHeights(wb, 1, rows = seq(2, nrow(d) + 1), heights = 42)

  # --- freeze header + auto-filter ---
  openxlsx::freezePane(wb, 1, firstRow = TRUE)
  openxlsx::addFilter(wb, 1, row = 1, cols = seq_along(d))

  openxlsx::saveWorkbook(wb, out_file, overwrite = TRUE)
  message("Wrote formatted workbook to ", out_file)
  invisible(out_file)
}

# --- internal helpers --------------------------------------------------------

# The distinct non-NA values of `x` joined by `sep`, or NA when there are none.
.join_distinct <- function(x, sep) {
  x <- unique(as.character(x[!is.na(x)]))
  if (length(x) == 0L) NA_character_ else paste(x, collapse = sep)
}

# The riskiest claim type among `x`, as crd_aud_scr_risk() ranks them, else
# the first given, else NA.
.riskiest_type <- function(x) {
  x <- x[!is.na(x)]
  c(intersect(c("statistic", "finding", "context"), x), x, NA_character_)[1L]
}

# Element-wise equality that treats two NAs as equal and NA vs a value as not.
.same_value <- function(x, y) {
  (is.na(x) & is.na(y)) | (!is.na(x) & !is.na(y) & x == y)
}

# One integer per distinct (section, paraphrase), numbered in order of first
# appearance.
.claim_group_ids <- function(section, paraphrase) {
  key <- paste(section, paraphrase, sep = "\r")
  match(key, unique(key))
}

# Whether every source of a claim matched, one value per row: "all_matched",
# "mixed" or "none_matched" on each row of a claim citing two or more sources,
# NA on a single-source claim. `group` names each row's claim. A row counts as
# matched when `verified` is auto, abstract_match, yes or corrected, and as not
# matched when it is no_match, no or NA; context, and any value outside the
# taxonomy, is left out of the count. A claim with nothing left to count is NA.
.group_flag <- function(group, verified) {
  verified <- as.character(verified)
  hit  <- verified %in% c("auto", "abstract_match", "yes", "corrected")
  miss <- is.na(verified) | verified %in% c("no_match", "no")
  out <- rep(NA_character_, length(group))
  for (g in unique(group[!is.na(group)])) {
    rows <- !is.na(group) & group == g
    if (sum(rows) < 2L) next
    n_hit  <- sum(hit[rows])
    n_miss <- sum(miss[rows])
    if (n_hit + n_miss == 0L) next
    out[rows] <- if (n_miss == 0L) "all_matched" else if (n_hit == 0L) "none_matched" else "mixed"
  }
  out
}

# The claim each row belongs to: its claim_group, or, on an audit written
# before claim_group existed, its (section, paraphrase).
.audit_claims <- function(d) {
  if ("claim_group" %in% names(d)) d$claim_group else .claim_group_ids(d$section, d$paraphrase)
}

# Stable claim numbers for crd_aud_upd(). `old` is the number each row's
# matched existing row carried (NA when new); `max_old` the largest number the
# existing audit used. Each claim, in order of first appearance, takes the
# number most of its rows carried (the smaller on a tie) unless an earlier
# claim took it; otherwise the next unused number above `max_old`.
.claim_group_stable <- function(section, paraphrase, old, max_old) {
  key <- paste(section, paraphrase, sep = "\r")
  out <- integer(length(key))
  taken <- integer()
  next_id <- as.integer(max_old)
  for (k in unique(key)) {
    rows <- key == k
    cand <- old[rows]
    cand <- cand[!is.na(cand) & !cand %in% taken]
    id <- if (length(cand) > 0L) {
      tab <- table(cand)
      as.integer(names(tab)[order(-tab, as.integer(names(tab)))][1L])
    } else {
      next_id <- next_id + 1L
      next_id
    }
    out[rows] <- id
    taken <- c(taken, id)
  }
  out
}

# A chapter's section and order come from its file name, `0100-habitat.Rmd`
# or `0100-habitat.qmd` (any case of `qmd`, #73). Any other name keeps its whole
# basename as the section, as before.
.chapter_ext <- "[.](Rmd|[qQ][mM][dD])$"

.section_name <- function(f) {
  sub(paste0("^[0-9]+-(.+)", .chapter_ext), "\\1", basename(f))
}

.chapter_order <- function(f) {
  as.integer(sub(paste0("^([0-9]+)-.*", .chapter_ext), "\\1", basename(f)))
}
