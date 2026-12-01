# review.R — interactive Shiny review app for citation audit CSVs

#' Launch an interactive review app for the citation audit CSV
#'
#' Opens a local Shiny app in your browser. Click any row to see the full
#' `paraphrase` and `quote` side by side, set `verified` from a dropdown,
#' add `notes`, and save changes back to the CSV. The CSV remains the source
#' of truth — git history is preserved.
#'
#' @section Workflow:
#' 1. Filter to `"auto"` rows (default on open). Rows that share one claim
#'    (`claim_group`, see [crd_aud_write()]) sit together, in document order,
#'    and the detail panel lists every source the claim cites, with its
#'    verdict and quote, whatever the filter hides.
#' 2. Click a row — full paraphrase and quote appear below.
#' 3. Read both, set `verified` to `yes` / `no` / `corrected` / `context`.
#' 4. Add a `notes` entry if the claim needs correction or explanation.
#' 5. Click **Update row** to apply, then **Save to CSV** when done.
#'
#' @section By claim:
#' The **By claim** switch in the top bar lists one row per claim instead: its
#' `claim_group`, how many sources it cites, its group flag (see
#' [crd_aud_score()], read from the verdicts as they stand now) and its text.
#' A claim is listed when any of its rows passes the filters. Click one to see
#' a card per source beside it: verdict, score, page, top quote, the other
#' candidate passages folded away, and its own `verified` and `notes`.
#' **Mark all** sets one verdict on every source of the claim, those the
#' filters hide included, and applies the notes typed on the cards;
#' **Update claim** applies each card's own values. Apply what you type
#' before switching views: an edit in one view redraws the other from the
#' data, and text typed there and not applied is lost.
#' The **Claim** filter shows one claim alone in either view. When the CSV has
#' a `group_flag` column, Save writes it afresh from the saved verdicts.
#'
#' The app notices when another session rewrites the CSV (for example
#' [crd_aud_verify_all()] or [crd_aud_score()] run in a terminal) and says so
#' in the top bar. **Reload CSV** reads it again, asking first if you have
#' unsaved edits, and **Save to CSV** asks before overwriting a file that
#' changed since it was loaded.
#'
#' Both questions offer **Reload and re-apply my edits**: the file is read
#' again and each unsaved edit (a `verified` or `notes` you changed) is put
#' back on its row, found by section, citation key and sentence, since
#' [crd_aud_upd()] renumbers `row_id`. An edit goes back where the cell still
#' holds what you changed, and a human verdict also goes over a machine one
#' (`auto`, `abstract_match`, `no_match`, `NA`) that another run wrote. The
#' file's value is kept, and the edit listed, when the row is gone or appears
#' twice, when someone else changed the cell since, or, for a verdict, when
#' the row now quotes another passage than the one you read. The edits that went back are
#' still unsaved: Save writes them with the other session's changes.
#'
#' @param audit_file `character(1)` path to the audit CSV produced by
#'   [crd_aud_write()].
#' @param launch_browser `logical(1)` open the app in the system browser.
#'   Default `TRUE`.
#' @return Called for side effects. Writes to `audit_file` on Save.
#' @export
#' @examples
#' \dontrun{
#' crd_aud_review("background/citation_audit.csv")
#' }
crd_aud_review <- function(audit_file, launch_browser = TRUE) {
  chk::chk_file(audit_file)
  for (pkg in c("shiny", "DT")) {
    if (!requireNamespace(pkg, quietly = TRUE)) {
      stop("Package '", pkg, "' is required. Install with: pak::pak('", pkg, "')")
    }
  }

  ui <- shiny::fluidPage(
    shiny::tags$head(shiny::tags$style(shiny::HTML("
      body { font-size: 13px; font-family: 'Aptos Narrow', sans-serif; }
      .topbar { background:#1a1a1a; color:white; padding:8px 16px;
                display:flex; align-items:center; gap:16px;
                margin:-15px -15px 14px -15px; }
      .topbar .prog { margin-left:auto; font-size:12px; color:#aaa; }
      .topbar .savemsg { font-size:12px; color:#aaa; }
      .detail-box { background:#f5f5f5; border:1px solid #ddd; border-radius:4px;
                    padding:10px 12px; font-size:13px; line-height:1.55;
                    min-height:72px; white-space:pre-wrap; word-break:break-word; }
      .col-lbl { font-size:10px; font-weight:700; color:#777;
                 text-transform:uppercase; letter-spacing:.04em; margin-bottom:5px; }
      .no-quote { color:#aaa; font-style:italic; }
      hr { margin: 10px 0; }
      .cand-toggle { cursor:pointer; color:#337ab7; font-size:12px;
                     margin-top:8px; user-select:none; }
      .cand-toggle:hover { text-decoration:underline; }
      .cand-item { background:#fafafa; border:1px solid #e0e0e0; border-radius:3px;
                   padding:6px 10px; margin-bottom:6px; font-size:12px; }
      .cand-meta { color:#888; font-size:11px; margin-bottom:3px; }
      .cand-text { white-space:pre-wrap; word-break:break-word; line-height:1.5; }
      .group-lbl { font-size:12px; font-weight:700; color:#555; margin-bottom:6px; }
      .group-tbl { font-size:12px; margin-bottom:10px; border-collapse:collapse; width:100%; }
      .group-tbl th, .group-tbl td { border-bottom:1px solid #e0e0e0; padding:3px 8px;
                                     text-align:left; vertical-align:top; }
      .group-tbl th { color:#777; font-size:10px; text-transform:uppercase; }
      .group-sel { background:#fff8e1; }
      .topbar .view-switch { margin:0; }
      .topbar .view-switch label { color:white; font-weight:normal; }
      .topbar .view-switch .form-group { margin-bottom:0; }
      .src-card { border:1px solid #ddd; border-radius:4px; padding:8px 10px;
                  margin-bottom:10px; background:#fff; }
      .src-card-head { font-weight:700; font-size:12px; margin-bottom:4px; }
      .claim-actions { display:flex; align-items:flex-end; gap:8px; margin:8px 0; }
      .claim-actions .form-group { margin-bottom:0; }
    "))),

    # Top bar
    shiny::div(class = "topbar",
      shiny::actionButton("save_btn", "Save to CSV",
        class = "btn-success btn-sm"),
      shiny::actionButton("reload_btn", "Reload CSV",
        class = "btn-default btn-sm"),
      shiny::uiOutput("save_msg"),
      shiny::uiOutput("disk_msg"),
      shiny::div(class = "view-switch",
        shiny::radioButtons("view", NULL,
          choices = c("By row" = "row", "By claim" = "claim"),
          selected = "row", inline = TRUE)
      ),
      shiny::div(class = "prog", shiny::textOutput("progress", inline = TRUE))
    ),

    # Filters — row 1: dropdowns
    shiny::fluidRow(
      shiny::column(2,
        shiny::selectInput("f_status", "Status:",
          choices  = c("auto", "abstract_match", "no_match", "corrected", "no",
                       "context", "yes", "(NA)" = "NA_", "All" = "all"),
          selected = "auto", width = "100%")
      ),
      shiny::column(3,
        shiny::selectInput("f_key", "Citation key:",
          choices = "all", selected = "all", width = "100%")
      ),
      shiny::column(3,
        shiny::selectInput("f_section", "Section:",
          choices = "all", selected = "all", width = "100%")
      ),
      shiny::column(2,
        shiny::selectInput("f_group", "Claim:",
          choices = "all", selected = "all", width = "100%")
      ),
      shiny::column(2,
        shiny::br(),
        shiny::checkboxInput("hide_done", "Hide yes / corrected", FALSE)
      )
    ),
    # Filters — row 2: text search
    shiny::fluidRow(
      shiny::column(5,
        shiny::textInput("f_paraphrase", "Paraphrase contains:",
          width = "100%", placeholder = "e.g. temperature, beaver, 38%")
      ),
      shiny::column(5,
        shiny::textInput("f_quote", "Quote contains:",
          width = "100%", placeholder = "e.g. spawning, embeddedness")
      ),
      shiny::column(2,
        shiny::br(),
        shiny::actionButton("f_clear", "Clear text",
          class = "btn-default btn-sm", style = "margin-top:3px;")
      )
    ),

    # By row: the table, with the selected row's detail below it
    shiny::conditionalPanel("input.view != 'claim'",
      DT::DTOutput("tbl"),
      shiny::hr(),
      shiny::uiOutput("detail")
    ),

    # By claim: one row per claim, with a card per source beside it
    shiny::conditionalPanel("input.view == 'claim'",
      shiny::fluidRow(
        shiny::column(5, DT::DTOutput("claims_tbl")),
        shiny::column(7, shiny::uiOutput("claim_detail"))
      )
    )
  )

  shiny::runApp(shiny::shinyApp(ui, .crd_aud_review_server(audit_file)), launch.browser = launch_browser)
}

.review_status_colours <- c(
  auto           = "#FFF2CC",
  abstract_match = "#D0E4F7",
  yes            = "#D9EAD3",
  no             = "#F4CCCC",
  corrected      = "#FCE5CD",
  no_match       = "#E2EFDA",
  context        = "#CFE2F3"
  )

.review_verified_choices <- c("auto", "abstract_match", "yes", "no", "corrected",
                              "no_match", "context", "(NA)" = "")

.review_score_colours <- c(
  "1" = "#F4CCCC",
  "2" = "#FCE5CD",
  "3" = "#FFF2CC",
  "4" = "#D9EAD3",
  "5" = "#B6D7A8",
  "6" = "#f0f0f0"
  )

# The app's server, built for one audit file. Separate from crd_aud_review()
# so it can be driven by shiny::testServer().
.crd_aud_review_server <- function(audit_file) {
  function(input, output, session) {

    dat     <- shiny::reactiveVal(
      readr::read_csv(audit_file, show_col_types = FALSE)
    )
    unsaved   <- shiny::reactiveVal(FALSE)
    last_save <- shiny::reactiveVal(NULL)
    # The file as it stood when last read or written, and as it stands now
    # (polled), so a rewrite by another session is noticed.
    loaded    <- shiny::reactiveVal(.review_file_stamp(audit_file))
    on_disk   <- shiny::reactivePoll(1000, session,
      checkFunc = function() .review_file_stamp(audit_file),
      valueFunc = function() .review_file_stamp(audit_file)
    )
    disk_changed <- shiny::reactive(!identical(on_disk(), loaded()))
    # The action a modal is waiting to confirm: "reload", "save" or NULL
    pending   <- shiny::reactiveVal(NULL)
    # The reviewer's unsaved edits, one per changed cell, keyed by the row's
    # (section, citation_key, paraphrase): `base` is the value the edit was
    # made over, `base_quote` the quote the reviewer read
    edits     <- shiny::reactiveVal(.review_no_edits())
    # The edits the last re-apply could not place, with the reason for each
    skipped   <- shiny::reactiveVal(NULL)

    do_reload <- function(reapply = FALSE) {
      if (!file.exists(audit_file)) {
        shiny::showNotification(paste("Cannot reload:", audit_file, "is gone."),
                                type = "error")
        return(invisible())
      }
      disk <- readr::read_csv(audit_file, show_col_types = FALSE)
      loaded(.review_file_stamp(audit_file))
      if (!reapply) {
        dat(disk)
        edits(.review_no_edits())
        unsaved(FALSE)
        return(invisible())
      }
      res <- .review_reapply(disk, shiny::isolate(edits()))
      dat(res$data)
      edits(res$applied)
      unsaved(nrow(res$applied) > 0L)
      skipped(res$skipped)
      if (nrow(res$skipped) > 0L) {
        shiny::showModal(shiny::modalDialog(
          title = "Edits not re-applied",
          shiny::p("These edits were not applied; the value on disk was kept."),
          shiny::tags$table(class = "group-tbl",
            shiny::tags$tr(lapply(c("Citation key", "Column", "Your value", "Why"),
                                  shiny::tags$th)),
            lapply(seq_len(nrow(res$skipped)), function(j) {
              k <- res$skipped[j, , drop = FALSE]
              shiny::tags$tr(
                shiny::tags$td(k$citation_key), shiny::tags$td(k$col),
                shiny::tags$td(if (is.na(k$new)) "(NA)" else k$new),
                shiny::tags$td(k$reason)
              )
            })
          ),
          easyClose = TRUE, footer = shiny::modalButton("OK")
        ))
      } else {
        shiny::showNotification(sprintf("Reloaded; %d edit%s re-applied.",
          nrow(res$applied), if (nrow(res$applied) == 1L) "" else "s"))
      }
    }
    do_save <- function() {
      d <- dat()
      # A stored group flag follows the verdicts saved with it. Written to the
      # file only: setting dat() would redraw the cards and drop what the
      # reviewer has typed there and not yet applied
      if ("group_flag" %in% names(d)) {
        d$group_flag <- .group_flag(.audit_claims(d), d$verified)
      }
      readr::write_csv(d, audit_file, na = "")
      loaded(.review_file_stamp(audit_file))
      edits(.review_no_edits())
      unsaved(FALSE)
      last_save(Sys.time())
      message("Saved ", nrow(dat()), " rows to ", audit_file)
    }
    ask <- function(action, text, confirm_id, confirm_label) {
      pending(action)
      shiny::showModal(shiny::modalDialog(
        text,
        footer = shiny::tagList(
          shiny::actionButton("modal_cancel", "Cancel"),
          if (unsaved())
            shiny::actionButton("reload_reapply", "Reload and re-apply my edits",
                                class = "btn-primary"),
          shiny::actionButton(confirm_id, confirm_label, class = "btn-danger")
        )
      ))
    }
    shiny::observeEvent(input$reload_reapply, {
      pending(NULL)
      shiny::removeModal()
      do_reload(reapply = TRUE)
    })
    shiny::observeEvent(input$modal_cancel, {
      pending(NULL)
      shiny::removeModal()
    })

    output$disk_msg <- shiny::renderUI({
      if (disk_changed()) {
        shiny::span(class = "savemsg", style = "color:#ffcc00;",
          "CSV changed on disk \u2014 Reload to see it")
      }
    })

    # Reload from disk, asking first when edits are unsaved
    shiny::observeEvent(input$reload_btn, {
      if (unsaved()) {
        ask("reload", paste(
          "Reloading discards your unsaved edits, unless you re-apply them",
          "to the file as it is now."
        ), "reload_confirm", "Discard and reload")
      } else {
        do_reload()
      }
    })
    shiny::observeEvent(input$reload_confirm, {
      pending(NULL)
      shiny::removeModal()
      do_reload()
    })

    # Populate filter dropdowns from data
    shiny::observe({
      d <- dat()
      # Each keeps its selection while it is still a choice, since an edit
      # changes dat() and runs this again; one a reload removed goes to "all"
      keys <- c("all", sort(unique(d$citation_key[!is.na(d$citation_key)])))
      shiny::updateSelectInput(session, "f_key", choices = keys,
        selected = .review_keep_choice(shiny::isolate(input$f_key), keys))
      secs <- c("all", sort(unique(d$section[!is.na(d$section)])))
      shiny::updateSelectInput(session, "f_section", choices = secs,
        selected = .review_keep_choice(shiny::isolate(input$f_section), secs))
      groups <- c("all", if ("claim_group" %in% names(d)) {
        as.character(sort(unique(as.integer(d$claim_group[!is.na(d$claim_group)]))))
      })
      shiny::updateSelectInput(session, "f_group", choices = groups,
        selected = .review_keep_choice(shiny::isolate(input$f_group), groups))
    })

    # Clear text filters
    shiny::observeEvent(input$f_clear, {
      shiny::updateTextInput(session, "f_paraphrase", value = "")
      shiny::updateTextInput(session, "f_quote", value = "")
    })

    # Filtered rows for table
    filtered <- shiny::reactive({
      d <- dat()
      if (input$f_status != "all") {
        if (input$f_status == "NA_") {
          d <- d[is.na(d$verified), ]
        } else {
          d <- d[!is.na(d$verified) & d$verified == input$f_status, ]
        }
      }
      # A blank filter (a selectize box cleared) means no filter
      on <- function(x) !is.null(x) && nzchar(x) && x != "all"
      if (on(input$f_key))
        d <- d[!is.na(d$citation_key) & d$citation_key == input$f_key, ]
      if (on(input$f_section))
        d <- d[!is.na(d$section) & d$section == input$f_section, ]
      f_group <- suppressWarnings(as.integer(input$f_group))
      if (on(input$f_group) && !is.na(f_group) && "claim_group" %in% names(d))
        d <- d[!is.na(d$claim_group) & d$claim_group == f_group, ]
      if (input$hide_done)
        d <- d[is.na(d$verified) | !d$verified %in% c("yes", "corrected"), ]

      # Text search — use paraphrase_eval if available
      f_para <- trimws(input$f_paraphrase)
      if (nzchar(f_para)) {
        para_col <- if ("paraphrase_eval" %in% names(d))
          dplyr::coalesce(d$paraphrase_eval, d$paraphrase)
        else
          d$paraphrase
        d <- d[grepl(f_para, para_col, ignore.case = TRUE, fixed = TRUE) &
                 !is.na(para_col), ]
      }
      f_quote <- trimws(input$f_quote)
      if (nzchar(f_quote)) {
        d <- d[grepl(f_quote, d$quote, ignore.case = TRUE, fixed = TRUE) &
                 !is.na(d$quote), ]
      }

      .review_sort(d, dat())
    })

    # Progress counter in top bar
    output$progress <- shiny::renderText({
      d <- dat()
      n_done  <- sum(d$verified %in% c("yes", "no", "corrected", "context"), na.rm = TRUE)
      n_auto  <- sum(!is.na(d$verified) & d$verified == "auto", na.rm = TRUE)
      n_total <- nrow(d)
      paste0(n_done, " reviewed \u00b7 ", n_auto, " auto \u00b7 ", n_total, " total")
    })

    output$save_msg <- shiny::renderUI({
      if (unsaved()) {
        shiny::span(class = "savemsg", style = "color:#ffcc00;", "Unsaved changes")
      } else if (!is.null(last_save())) {
        shiny::span(class = "savemsg",
          paste("Saved", format(last_save(), "%H:%M:%S")))
      }
    })

    # Table — show truncated text, colour verified
    trunc_chr <- function(x, n = 90) {
      ifelse(!is.na(x) & nchar(x) > n, paste0(substr(x, 1L, n - 3L), "..."), x)
    }

    output$tbl <- DT::renderDT({
      d <- filtered()
      col_widths <- c(
        row_id = "40px", claim_group = "40px", section = "80px",
        citation_key = "150px", review_score = "45px", review_flag = "140px",
        group_flag = "90px",
        paraphrase = "270px", quote = "270px", verified = "75px",
        page_or_section = "50px", notes = "150px"
      )
      # The group flag as the verdicts stand now, not as last scored, with
      # each row's claim found as crd_aud_score() and Save find it
      if ("claim_group" %in% names(d) || "group_flag" %in% names(d)) {
        d$group_flag <- .review_live_flag(d, dat())
      }
      show_cols <- intersect(names(col_widths), names(d))
      d_show <- d[, show_cols, drop = FALSE]
      d_show$paraphrase  <- trunc_chr(d_show$paraphrase)
      d_show$quote       <- trunc_chr(d_show$quote)
      if ("review_flag" %in% names(d_show))
        d_show$review_flag <- trunc_chr(d_show$review_flag, n = 40)

      dt <- DT::datatable(
        d_show,
        selection = "single",
        rownames  = FALSE,
        options   = list(
          pageLength = 10,
          scrollX    = TRUE,
          dom        = "tip",
          # Keyed by name, so a column absent from this audit shifts nothing
          columnDefs = lapply(seq_along(show_cols), function(j) {
            list(width = col_widths[[show_cols[j]]], targets = j - 1L)
          })
        )
      ) |>
        DT::formatStyle("verified",
          backgroundColor = DT::styleEqual(
            names(.review_status_colours), unname(.review_status_colours)
          )
        )

      if ("review_score" %in% names(d_show)) {
        dt <- dt |>
          DT::formatStyle("review_score",
            backgroundColor = DT::styleEqual(
              names(.review_score_colours), unname(.review_score_colours)
            ),
            fontWeight = "bold",
            textAlign  = "center"
          )
      }
      dt
    }, server = TRUE)

    # Selected row (matched back to full data by row_id)
    sel_row <- shiny::reactive({
      s <- input$tbl_rows_selected
      if (is.null(s) || length(s) == 0L) return(NULL)
      frow <- filtered()[s, , drop = FALSE]
      if (!"row_id" %in% names(frow)) return(frow[1L, , drop = FALSE])
      matches <- dat()[dat()$row_id == frow$row_id[1L], , drop = FALSE]
      matches[1L, , drop = FALSE]
    })

    # Detail panel below table
    output$detail <- shiny::renderUI({
      row <- sel_row()
      if (is.null(row) || nrow(row) == 0L) {
        return(shiny::p(style = "color:#999; font-size:12px; padding:4px 0;",
          "Click a row above to review it."))
      }

      quote_content <- if (is.na(row$quote) || row$quote == "") {
        shiny::div(class = "no-quote", "(no quote \u2014 no_match or NA)")
      } else {
        shiny::div(class = "detail-box", row$quote)
      }

      loc <- if (!is.na(row$page_or_section))
        paste0(" \u00b7 p/\u00a7\u00a0", row$page_or_section) else ""

      cand_panel <- .review_cand_panel(row)

      group_label <- .review_group_label(row, dat())
      group_rows  <- .review_group_rows(row, dat())
      group_panel <- if (!is.null(group_rows)) {
        shiny::tags$table(class = "group-tbl",
          shiny::tags$tr(lapply(c("Citation key", "Verified", "Score", "Quote"),
                                shiny::tags$th)),
          lapply(seq_len(nrow(group_rows)), function(j) {
            g <- group_rows[j, , drop = FALSE]
            shiny::tags$tr(
              class = if (identical(g$row_id, row$row_id)) "group-sel",
              shiny::tags$td(g$citation_key),
              shiny::tags$td(.review_verdict_label(g)),
              shiny::tags$td(if ("review_score" %in% names(g) && !is.na(g$review_score))
                               g$review_score else ""),
              shiny::tags$td(if (is.na(g$quote)) "" else trunc_chr(g$quote, n = 160))
            )
          })
        )
      }

      abstract_note <- if (!identical(.review_verdict_label(row),
                                      if (is.na(row$verified)) "(NA)" else row$verified)) {
        shiny::div(class = "cand-meta", paste("abstract check:", row$abstract_check))
      }

      shiny::tagList(
        if (!is.null(group_label)) shiny::div(class = "group-lbl", group_label),
        group_panel,
        shiny::fluidRow(
          shiny::column(6,
            shiny::div(class = "col-lbl", "Paraphrase \u2014 what the report claims"),
            shiny::div(class = "detail-box",
              if ("paraphrase_eval" %in% names(row) && !is.na(row$paraphrase_eval) && row$paraphrase_eval != "")
                row$paraphrase_eval
              else
                row$paraphrase
            )
          ),
          shiny::column(6,
            shiny::div(class = "col-lbl",
              paste0("Quote from source", loc, " \u2014 ", row$citation_key)),
            quote_content,
            abstract_note,
            cand_panel
          )
        ),
        shiny::br(),
        shiny::fluidRow(
          shiny::column(3,
            shiny::selectInput("edit_verified", "Set verified:",
              choices  = .review_verdict_choices(row$verified),
              selected = ifelse(is.na(row$verified), "", row$verified),
              width    = "100%")
          ),
          shiny::column(6,
            shiny::textAreaInput("edit_notes", "Notes:",
              value = ifelse(is.na(row$notes) || row$notes == "", "", row$notes),
              rows  = 2, width = "100%",
              placeholder = "Record discrepancy, corrected text, or reason for no/context")
          ),
          shiny::column(3,
            shiny::br(),
            shiny::actionButton("update_row", "Update row",
              class = "btn-primary btn-sm", style = "margin-top:3px;")
          )
        )
      )
    })

    # --- by claim -------------------------------------------------------------

    claims <- shiny::reactive(.review_claims(filtered(), dat()))
    # The selected claim by its number, so an edit that redraws the claim list
    # keeps it selected, and its cards stay open when a filter then hides it
    sel_claim <- shiny::reactiveVal(NULL)
    shiny::observeEvent(input$claims_tbl_rows_selected, {
      s <- input$claims_tbl_rows_selected[1L]
      cl <- claims()
      if (!is.na(s) && s <= nrow(cl)) sel_claim(cl$claim_group[s])
    })

    output$claims_tbl <- DT::renderDT({
      cl <- claims()
      cl$claim <- trunc_chr(cl$claim, n = 120)
      DT::datatable(
        cl[, c("claim_group", "n", "flag", "claim"), drop = FALSE],
        colnames  = c("Claim", "Sources", "Flag", "Claim text"),
        selection = list(mode = "single",
                         selected = match(shiny::isolate(sel_claim()), cl$claim_group)),
        rownames  = FALSE,
        options   = list(pageLength = 15, dom = "tip", scrollX = TRUE)
      ) |>
        DT::formatStyle("flag",
          backgroundColor = DT::styleEqual(
            c("all_matched", "mixed", "none_matched"),
            c("#D9EAD3", "#FCE5CD", "#F4CCCC")
          )
        )
    }, server = TRUE)

    # Every row of the selected claim, whatever the filters hide
    claim_rows <- shiny::reactive({
      g <- sel_claim()
      d <- dat()
      if (is.null(g) || !"claim_group" %in% names(d)) return(NULL)
      d <- d[!is.na(d$claim_group) & d$claim_group == g, , drop = FALSE]
      d[order(d$row_id), , drop = FALSE]
    })

    output$claim_detail <- shiny::renderUI({
      if (!"claim_group" %in% names(dat())) {
        return(shiny::p(style = "color:#999; font-size:12px;",
          "This audit has no claim_group column; run crd_aud_upd() to add one."))
      }
      rows <- claim_rows()
      if (is.null(rows) || nrow(rows) == 0L) {
        return(shiny::p(style = "color:#999; font-size:12px; padding:4px 0;",
          "Click a claim to review its sources."))
      }
      first <- rows[1L, , drop = FALSE]
      flag <- .group_flag(rows$claim_group, rows$verified)[1L]
      head <- sprintf("Claim %d, %d citation%s%s", as.integer(first$claim_group),
                      nrow(rows), if (nrow(rows) == 1L) "" else "s",
                      if (is.na(flag)) "" else paste0(" \u00b7 ", flag))
      cards <- lapply(seq_len(nrow(rows)), function(j) {
        r <- rows[j, , drop = FALSE]
        id <- r$row_id
        meta <- c(
          if ("review_score" %in% names(r) && !is.na(r$review_score))
            paste("score", r$review_score),
          if (!is.na(r$page_or_section))
            paste0("p/\u00a7\u00a0", r$page_or_section)
        )
        shiny::div(class = "src-card",
          shiny::div(class = "src-card-head",
            paste0(r$citation_key, " \u2014 ", .review_verdict_label(r))),
          if (length(meta) > 0L)
            shiny::div(class = "cand-meta", paste(meta, collapse = " \u00b7 ")),
          if (is.na(r$quote) || r$quote == "")
            shiny::div(class = "no-quote", "(no quote \u2014 no_match or NA)")
          else
            shiny::div(class = "detail-box", r$quote),
          .review_cand_panel(r),
          shiny::fluidRow(
            shiny::column(4,
              shiny::selectInput(paste0("card_verified_", id), "Verified:",
                choices  = .review_verdict_choices(r$verified),
                selected = ifelse(is.na(r$verified), "", r$verified),
                width    = "100%")
            ),
            shiny::column(8,
              shiny::textAreaInput(paste0("card_notes_", id), "Notes:",
                value = ifelse(is.na(r$notes), "", r$notes),
                rows = 1, width = "100%")
            )
          )
        )
      })
      shiny::tagList(
        shiny::div(class = "group-lbl", head),
        shiny::div(class = "col-lbl", "Paraphrase \u2014 what the report claims"),
        shiny::div(class = "detail-box",
          if ("paraphrase_eval" %in% names(first) && !is.na(first$paraphrase_eval) &&
                first$paraphrase_eval != "")
            first$paraphrase_eval
          else
            first$paraphrase
        ),
        shiny::div(class = "claim-actions",
          shiny::selectInput("mark_all_status", "Mark all:",
            choices = c("yes", "no", "corrected", "context"), width = "140px"),
          shiny::actionButton("mark_all", "Apply to every source",
            class = "btn-default btn-sm")
        ),
        cards,
        shiny::actionButton("update_claim", "Update claim",
          class = "btn-primary btn-sm")
      )
    })

    # Set one column of rows `idx` in `d`, returning `d`. Every edit the app
    # makes goes through here.
    set_cells <- function(d, idx, col, value) {
      value <- if (is.null(value) || identical(value, "")) NA_character_ else value
      log <- shiny::isolate(edits())
      for (i in idx) {
        old <- as.character(d[[col]][i])
        if (.same_value(old, value)) next
        hit <- which(.same_value(log$section, d$section[i]) &
                       .same_value(log$citation_key, d$citation_key[i]) &
                       .same_value(log$paraphrase, d$paraphrase[i]) &
                       log$col == col)
        if (length(hit) > 0L) {
          log$new[hit] <- value
          # Set back to where it started: nothing left to re-apply
          log <- log[!(seq_len(nrow(log)) %in% hit & .same_value(log$base, value)), ,
                     drop = FALSE]
        } else {
          log <- rbind(log, data.frame(
            section = d$section[i], citation_key = d$citation_key[i],
            paraphrase = d$paraphrase[i], col = col, base = old, new = value,
            base_quote = as.character(d$quote[i])
          ))
        }
        d[[col]][i] <- value
      }
      edits(log)
      d
    }

    shiny::observeEvent(input$mark_all, {
      rows <- claim_rows()
      if (is.null(rows) || nrow(rows) == 0L) return()
      # A cleared box sends "": never read that as clearing every verdict
      if (!isTRUE(input$mark_all_status %in% c("yes", "no", "corrected", "context"))) return()
      d <- dat()
      # Notes typed on a card and not yet applied go in first: the verdicts
      # below redraw every card from dat()
      for (id in rows$row_id) {
        n <- input[[paste0("card_notes_", id)]]
        if (!is.null(n)) d <- set_cells(d, which(d$row_id == id), "notes", n)
      }
      d <- set_cells(d, which(d$row_id %in% rows$row_id), "verified",
                     input$mark_all_status)
      dat(d)
      unsaved(TRUE)
    })

    shiny::observeEvent(input$update_claim, {
      rows <- claim_rows()
      if (is.null(rows) || nrow(rows) == 0L) return()
      d <- dat()
      for (id in rows$row_id) {
        idx <- which(d$row_id == id)
        if (length(idx) != 1L) next
        v <- input[[paste0("card_verified_", id)]]
        n <- input[[paste0("card_notes_", id)]]
        if (!is.null(v)) d <- set_cells(d, idx, "verified", v)
        if (!is.null(n)) d <- set_cells(d, idx, "notes", n)
      }
      dat(d)
      unsaved(TRUE)
    })

    # --- by row ---------------------------------------------------------------

    # Apply edit to reactive data
    shiny::observeEvent(input$update_row, {
      row <- sel_row()
      if (is.null(row) || nrow(row) == 0L) return()

      d   <- dat()
      idx <- if ("row_id" %in% names(d)) {
        which(d$row_id == row$row_id)
      } else {
        which(d$citation_key == row$citation_key &
              d$paraphrase   == row$paraphrase)[1L]
      }
      if (length(idx) != 1L) return()

      d <- set_cells(d, idx, "verified", input$edit_verified)
      d <- set_cells(d, idx, "notes", input$edit_notes)

      dat(d)
      unsaved(TRUE)
    })

    # Save to CSV, asking first when another session rewrote it since load
    shiny::observeEvent(input$save_btn, {
      if (disk_changed()) {
        ask("save", paste(
          "The CSV changed on disk since it was loaded, perhaps by",
          "crd_aud_verify_all() or crd_aud_score() in another session.",
          "Saving overwrites those changes. Reload and re-apply keeps them",
          "and puts your edits back on top."
        ), "save_confirm", "Overwrite")
      } else {
        do_save()
      }
    })
    shiny::observeEvent(input$save_confirm, {
      pending(NULL)
      shiny::removeModal()
      do_save()
    })
  }
}

# --- review helpers ----------------------------------------------------------

# A file's modification time and size, compared to notice a rewrite.
.review_file_stamp <- function(path) {
  paste(as.numeric(file.mtime(path)), file.size(path))
}

# Order rows so each claim's citations sit together, claims in document order:
# by the first row_id of the claim's group in the full audit `full`, then by
# row_id. A row with no claim_group stands at its own row_id.
.review_sort <- function(d, full) {
  if (nrow(d) == 0L || !"row_id" %in% names(d)) return(d)
  g <- d$row_id
  if ("claim_group" %in% names(d) && "claim_group" %in% names(full)) {
    first <- tapply(full$row_id, full$claim_group, min)
    at <- first[as.character(d$claim_group)]
    g[!is.na(at)] <- at[!is.na(at)]
  }
  d[order(g, d$row_id), , drop = FALSE]
}

# A row's verdict as shown in the app: `no_match` carries its abstract check
# (see crd_aud_verify_abstract()) when there is one.
.review_verdict_label <- function(row) {
  v <- if (is.na(row$verified[1L])) "(NA)" else row$verified[1L]
  if (v == "no_match" && "abstract_check" %in% names(row) &&
        !is.na(row$abstract_check[1L])) {
    v <- paste0(v, " (abstract check: ", row$abstract_check[1L], ")")
  }
  v
}

# Every row of the selected row's claim in the full audit `full`, in row
# order, when the claim cites more than one source; NULL otherwise.
.review_group_rows <- function(row, full) {
  if (is.null(.review_group_label(row, full))) return(NULL)
  g <- full[!is.na(full$claim_group) & full$claim_group == row$claim_group[1L], ,
            drop = FALSE]
  g[order(g$row_id), , drop = FALSE]
}

# "Group N, k citations" for a row whose claim cites more than one source in
# the full audit `full`; NULL otherwise.
.review_group_label <- function(row, full) {
  if (!"claim_group" %in% names(row) || is.na(row$claim_group[1L])) return(NULL)
  k <- sum(full$claim_group == row$claim_group[1L], na.rm = TRUE)
  if (k < 2L) return(NULL)
  sprintf("Group %d, %d citations", as.integer(row$claim_group[1L]), k)
}

# One row per claim that has a row in `d`, in document order: its
# claim_group, number of citations and group flag (from the full audit
# `full`, so a filter hides no source from the count), and its claim text.
.review_claims <- function(d, full) {
  empty <- data.frame(claim_group = integer(), n = integer(),
                      flag = character(), claim = character())
  if (nrow(d) == 0L || !"claim_group" %in% names(full)) return(empty)
  g <- unique(d$claim_group[!is.na(d$claim_group)])
  if (length(g) == 0L) return(empty)
  full <- full[order(full$row_id), , drop = FALSE]
  flag <- .group_flag(full$claim_group, full$verified)
  text <- if ("paraphrase_eval" %in% names(full)) {
    dplyr::coalesce(full$paraphrase_eval, full$paraphrase)
  } else {
    full$paraphrase
  }
  first <- match(g, full$claim_group)
  out <- data.frame(
    claim_group = as.integer(g),
    n           = vapply(g, function(x) sum(full$claim_group == x, na.rm = TRUE), integer(1)),
    flag        = flag[first],
    claim       = text[first]
  )
  out[order(first), , drop = FALSE]
}

# A row's other candidate passages (rank 2 and after, from candidate_quotes),
# folded behind a toggle; NULL when it has none.
.review_cand_panel <- function(row) {
  if (!"candidate_quotes" %in% names(row) || is.na(row$candidate_quotes) ||
        !nzchar(row$candidate_quotes)) {
    return(NULL)
  }
  cands <- tryCatch(jsonlite::fromJSON(row$candidate_quotes), error = function(e) NULL)
  if (is.null(cands) || !is.data.frame(cands) || nrow(cands) <= 1L) return(NULL)
  alt <- cands[cands$rank > 1L, , drop = FALSE]
  if (nrow(alt) == 0L) return(NULL)
  items <- lapply(seq_len(nrow(alt)), function(j) {
    shiny::div(class = "cand-item",
      shiny::div(class = "cand-meta",
        paste0("Rank ", alt$rank[j],
               " \u00b7 score ", alt$score[j],
               " \u00b7 p/\u00a7\u00a0", alt$location[j])),
      shiny::div(class = "cand-text", alt$text[j])
    )
  })
  toggle_id <- paste0("cand_toggle_", sample.int(1e6, 1))
  shiny::tagList(
    shiny::tags$div(
      class = "cand-toggle",
      onclick = paste0(
        "var el=document.getElementById('", toggle_id, "');",
        "el.style.display=el.style.display==='none'?'block':'none';",
        "this.textContent=el.style.display==='none'?",
        "'\u25b6 Other candidates (", nrow(alt), ")':'\u25bc Other candidates (", nrow(alt), ")';"
      ),
      paste0("\u25b6 Other candidates (", nrow(alt), ")")
    ),
    shiny::tags$div(id = toggle_id, style = "display:none; margin-top:6px;", items)
  )
}

.review_no_edits <- function() {
  data.frame(section = character(), citation_key = character(),
             paraphrase = character(), col = character(), base = character(),
             new = character(), base_quote = character())
}

# Put unsaved `edits` (see .review_no_edits()) back onto `disk`, the audit as
# another session left it. Each edit finds its row by (section, citation_key,
# paraphrase), since crd_aud_upd() renumbers row_id. It is applied where the
# cell still holds the value the edit was made over; a verdict edit also over
# a machine verdict, when the edit is a human one. It is not applied, and is
# named, when its row is gone or held twice, when the cell now holds another
# value (a different review), or when a verdict edit's row now quotes another
# passage than the one the reviewer read. An edit disk already holds needs
# nothing. Returns `data`, `applied` (the edits still to save, each based on
# the value it was applied over) and `skipped` (with a `reason`).
.review_reapply <- function(disk, edits) {
  machine <- c("auto", "abstract_match", "no_match")
  human   <- c("yes", "no", "corrected", "context")
  applied <- .review_no_edits()
  skipped <- cbind(.review_no_edits(), reason = character())
  for (j in seq_len(nrow(edits))) {
    e <- edits[j, , drop = FALSE]
    rows <- which(.same_value(disk$section, e$section) &
                    .same_value(disk$citation_key, e$citation_key) &
                    .same_value(disk$paraphrase, e$paraphrase))
    why <- NULL
    if (length(rows) == 0L) {
      why <- "its sentence is no longer in the audit"
    } else if (length(rows) > 1L) {
      why <- "its sentence and key are on more than one row"
    } else {
      cur <- as.character(disk[[e$col]][rows])
      if (.same_value(cur, e$new)) next
      if (e$col == "verified" && !.same_value(as.character(disk$quote[rows]), e$base_quote)) {
        why <- "the quote changed since you reviewed it"
      } else if (.same_value(cur, e$base) ||
                   (e$col == "verified" && (is.na(cur) || cur %in% machine) &&
                      e$new %in% human)) {
        disk[[e$col]][rows] <- e$new
        e$base <- cur
        e$base_quote <- as.character(disk$quote[rows])
        applied <- rbind(applied, e)
      } else {
        why <- paste0("changed on disk to ", if (is.na(cur)) "(NA)" else cur)
      }
    }
    if (!is.null(why)) skipped <- rbind(skipped, cbind(e, reason = why))
  }
  list(data = disk, applied = applied, skipped = skipped)
}

# `current` when it is still one of `choices`, else "all".
.review_keep_choice <- function(current, choices) {
  if (length(current) == 1L && !is.na(current) && current %in% choices) current else "all"
}

# The group flag of each row of `d` as the verdicts of the full audit `full`
# stand now, each row's claim found as crd_aud_score() finds it.
.review_live_flag <- function(d, full) {
  .group_flag(.audit_claims(full), full$verified)[match(d$row_id, full$row_id)]
}

# The verdict choices for a row's dropdown, with its own value added when it
# is not among them (a hand-edited CSV), so the dropdown shows and sends that
# value rather than the first choice.
.review_verdict_choices <- function(current) {
  v <- as.character(current)[1L]
  if (is.na(v) || v %in% .review_verified_choices) return(.review_verified_choices)
  names(v) <- v
  c(v, .review_verified_choices)
}
