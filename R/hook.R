# hook.R — the git pre-commit hook: crd_hook_install() and crd_hook_check()

.crd_hook_pattern <- "^[0-9]{4}-.*\\.Rmd$"
# crd_aud_upd()'s default, the chapters a report keeps out of the audit
.crd_hook_exclude <- "(references|session-info|report-change-log)"

#' Install the cred pre-commit hook in a report's git repository
#'
#' Copies the hook that ships with cred into the repository's hooks directory,
#' so every `git commit` runs [crd_hook_check()] first. The hook stops a commit
#' whose staged audit CSV holds a claim that turned `no_match` in this commit,
#' and reports how many staged rows are still unverified. See
#' [crd_hook_check()] for exactly what it checks.
#'
#' The audit CSV path, the chapter directory, `pattern` and `exclude` are
#' written into the hook, as is the path of this R's `Rscript`, which the hook uses when
#' `Rscript` is not on the `PATH` a git client gives it.
#'
#' **Limitations.**
#' - `git commit --no-verify` skips the hook, for one commit.
#' - The hook does not run [crd_aud_verify_all()], which is too slow for a
#'   commit: run it in the session.
#' - Without `Rscript`, or without a cred that has [crd_hook_check()], the hook
#'   prints one line and lets the commit through, so a shared repository does
#'   not block collaborators who do not use R.
#' - `Rscript` runs without `--vanilla`, so a project's `.Rprofile` (renv, for
#'   example) runs on every commit, and puts the project's library first.
#' - With `git commit --amend`, a `no_match` row the amended commit introduced
#'   is already in `HEAD`, so it does not block.
#' - Hooks live in the repository's shared hooks directory, so one install
#'   covers every worktree of it.
#'
#' To call the check from a hook you already have (the pre-commit framework,
#' husky), add this line to it instead of installing:
#'
#' ```sh
#' Rscript -e 'quit(status = nrow(cred::crd_hook_check("qa/citation_audit.csv")) > 0L)'
#' ```
#'
#' @param repo_dir `character(1)` a directory inside the repository.
#'   Default `"."`.
#' @param audit_csv `character(1)` the audit CSV, relative to the repository's
#'   top level. Default `"qa/citation_audit.csv"`.
#' @param rmd_dir `character(1)` the directory holding the chapter files,
#'   relative to the top level. Default `"."`.
#' @param pattern `character(1)` regex selecting chapter files, as for
#'   [crd_aud_upd()]. Default bookdown's numbered chapters; Quarto's are
#'   `"^[0-9]{4}-.*\\.qmd$"`.
#' @param exclude `character(1)` regex for chapter files to leave out, as for
#'   [crd_aud_upd()], whose default it takes. Give the hook the value your own
#'   [crd_aud_upd()] calls use, or its update drops the rows of the chapters
#'   they keep.
#' @param overwrite `logical(1)` replace an existing `pre-commit` hook.
#'   Default `FALSE`.
#' @return Invisibly, the path of the installed hook.
#' @seealso [crd_hook_check()], which the hook runs.
#' @export
#' @examples
#' if (nzchar(Sys.which("git"))) {
#'   repo <- tempfile("report_")
#'   dir.create(repo)
#'   system2("git", c("init", "-q", shQuote(repo)))
#'   # Keeps this example inside the temporary repository even where a global
#'   # core.hooksPath is set
#'   system2("git", c("-C", shQuote(repo), "config", "core.hooksPath", ".git/hooks"))
#'
#'   hook <- crd_hook_install(repo)
#'   grep("^AUDIT_CSV=", readLines(hook), value = TRUE)
#'   unlink(repo, recursive = TRUE)
#' }
crd_hook_install <- function(repo_dir = ".",
                             audit_csv = "qa/citation_audit.csv",
                             rmd_dir = ".",
                             pattern = .crd_hook_pattern,
                             exclude = .crd_hook_exclude,
                             overwrite = FALSE) {
  chk::chk_string(repo_dir)
  chk::chk_string(audit_csv)
  chk::chk_string(rmd_dir)
  chk::chk_string(pattern)
  chk::chk_string(exclude)
  chk::chk_flag(overwrite)
  settings <- c(audit_csv = audit_csv, rmd_dir = rmd_dir, pattern = pattern,
                exclude = exclude)
  for (nm in names(settings)) {
    if (grepl("[\r\n]", settings[[nm]])) {
      stop("`", nm, "` holds a newline, which the hook cannot hold.", call. = FALSE)
    }
    if (grepl("'", settings[[nm]], fixed = TRUE)) {
      stop("`", nm, "` holds a single quote, which the hook cannot quote.", call. = FALSE)
    }
  }
  audit_csv <- .crd_hook_rel(audit_csv, "audit_csv")
  rmd_dir <- .crd_hook_rel(rmd_dir, "rmd_dir")
  # An invalid regex would make the check error, and so stop, every commit
  for (nm in c("pattern", "exclude")) {
    ok <- tryCatch({
      suppressWarnings(grepl(settings[[nm]], ""))
      TRUE
    }, error = function(e) FALSE)
    if (!ok) stop("`", nm, "` is not a valid regular expression.", call. = FALSE)
  }

  root <- .crd_git_root(repo_dir)
  hooks <- .crd_git(root, c("rev-parse", "--path-format=absolute", "--git-path", "hooks"))
  if (!identical(hooks$status, 0L) || length(hooks$out) != 1L) {
    stop("Could not find the hooks directory of ", root, ".", call. = FALSE)
  }
  dest <- file.path(hooks$out, "pre-commit")
  if (file.exists(dest) && !overwrite) {
    stop("A pre-commit hook already exists at ", dest, ". Pass `overwrite = TRUE` ",
         "to replace it, or call the check from it (see ?crd_hook_install).",
         call. = FALSE)
  }

  template <- system.file("hooks", "pre-commit", package = "cred", mustWork = TRUE)
  lines <- readLines(template)
  rscript <- file.path(R.home("bin"), "Rscript")
  if (grepl("['\r\n]", rscript)) rscript <- ""
  set <- function(lines, var, value) {
    i <- grep(paste0("^", var, "="), lines)
    if (length(i) != 1L) stop("The hook template has no single ", var, " line.", call. = FALSE)
    lines[i] <- paste0(var, "='", value, "'")
    lines
  }
  lines <- set(lines, "AUDIT_CSV", audit_csv)
  lines <- set(lines, "RMD_DIR", if (nzchar(rmd_dir)) rmd_dir else ".")
  lines <- set(lines, "PATTERN", pattern)
  lines <- set(lines, "EXCLUDE", exclude)
  lines <- set(lines, "RSCRIPT_FALLBACK", rscript)

  dir.create(dirname(dest), recursive = TRUE, showWarnings = FALSE)
  # A binary connection writes LF on every platform; CRLF breaks the shebang
  con <- file(dest, open = "wb")
  writeLines(lines, con, sep = "\n")
  close(con)
  Sys.chmod(dest, "0755")
  message("Installed the cred pre-commit hook at ", dest, "; it checks ", audit_csv,
          ". Every worktree of this repository shares it.")
  invisible(dest)
}

#' Check the staged citation audit before a commit
#'
#' What the hook installed by [crd_hook_install()] runs. It returns the rows
#' that should stop the commit: rows of the **staged** audit CSV whose
#' `verified` is `no_match` and that were not `no_match` in `HEAD` (or, during
#' a merge, in `MERGE_HEAD`), matched on `(section, citation_key, paraphrase)`.
#' A row is `no_match` when [crd_aud_verify_all()] found no passage in its
#' source scoring above the threshold. A `no_match` already committed, and a
#' person's `no`, do not block, so an audit's existing debt never stops a
#' repository from committing. With no audit in `HEAD`, every staged
#' `no_match` row is new. Rewording a committed `no_match` sentence makes it a
#' new row: where [crd_aud_upd()] carries the verdict to the reworded
#' sentence, it blocks again until it is reviewed; where it cannot (see its
#' `min_similarity`), the new row is unverified and does not block.
#'
#' When a chapter file is staged (added, changed or deleted), it first runs
#' [crd_aud_upd()] on the working copy of the CSV, so new citations get rows,
#' and leaves the result unstaged, to be checked with `git diff` and staged.
#' It does so only when the working copy matches the staged one: a review
#' saved but not yet staged lives only in the working copy, and an update that
#' could not place it would lose it. An update that cannot run (the chapters
#' moved out of `rmd_dir`, say) is reported and does not stop the commit.
#'
#' It prints one line, counting the staged copy:
#' `cred audit: <n> unverified | <n> new no_match`.
#'
#' @param audit_csv `character(1)` the audit CSV, relative to the repository's
#'   top level. Default `"qa/citation_audit.csv"`.
#' @param repo_dir `character(1)` a directory inside the repository.
#'   Default `"."`.
#' @inheritParams crd_hook_install
#' @return Invisibly, a [tibble][tibble::tibble] of the staged rows that block
#'   the commit; zero rows when nothing does.
#' @seealso [crd_hook_install()]
#' @export
#' @examples
#' if (nzchar(Sys.which("git"))) {
#'   repo <- tempfile("report_")
#'   dir.create(file.path(repo, "qa"), recursive = TRUE)
#'   system2("git", c("init", "-q", shQuote(repo)))
#'   csv <- file.path(repo, "qa", "citation_audit.csv")
#'   writeLines(c(
#'     "section,citation_key,verified,paraphrase",
#'     "0100-habitat.Rmd,smith2020,no_match,The treaty allocates harvest."
#'   ), csv)
#'   system2("git", c("-C", shQuote(repo), "add", "qa/citation_audit.csv"))
#'
#'   # Nothing is committed yet, so the staged no_match row is new and blocks
#'   crd_hook_check("qa/citation_audit.csv", repo_dir = repo)
#'   unlink(repo, recursive = TRUE)
#' }
crd_hook_check <- function(audit_csv = "qa/citation_audit.csv",
                           repo_dir = ".",
                           rmd_dir = ".",
                           pattern = .crd_hook_pattern,
                           exclude = .crd_hook_exclude) {
  chk::chk_string(audit_csv)
  chk::chk_string(repo_dir)
  chk::chk_string(rmd_dir)
  chk::chk_string(pattern)
  chk::chk_string(exclude)
  rel <- .crd_hook_rel(audit_csv, "audit_csv")
  rmd_rel <- .crd_hook_rel(rmd_dir, "rmd_dir")
  root <- .crd_git_root(repo_dir)
  csv_path <- file.path(root, rel)
  in_index <- .crd_git_ok(root, c("cat-file", "-e", paste0(":", rel)))

  # A staged chapter: update the working CSV, when that cannot lose a review
  staged <- .crd_git_staged(root)
  dirs <- dirname(staged)
  dirs[dirs == "."] <- ""
  chapter <- dirs == rmd_rel & grepl(pattern, basename(staged)) &
    !grepl(exclude, basename(staged))
  if (any(chapter) && in_index && file.exists(csv_path)) {
    if (.crd_git_ok(root, c("diff", "--quiet", "--", rel))) {
      before <- tools::md5sum(csv_path)
      # The update is a convenience: when it cannot run (the staged change
      # moved every chapter out of rmd_dir, or rmd_dir itself), say so and go
      # on, so only a new no_match row decides the commit. The failure is
      # recorded here and reported after tryCatch() returns.
      failed <- tryCatch({
        crd_aud_upd(csv_path, rmd_dir = file.path(root, if (nzchar(rmd_rel)) rmd_rel else "."),
                    pattern = pattern, exclude = exclude)
        NULL
      }, error = function(e) conditionMessage(e))
      if (!is.null(failed)) {
        message("cred hook: crd_aud_upd() could not run (", failed, "); the audit was not ",
                "updated. If the chapters moved, reinstall the hook with the new `rmd_dir`.")
      } else if (!identical(unname(tools::md5sum(csv_path)), unname(before))) {
        message("cred hook: crd_aud_upd() updated ", rel, ", which is not staged: ",
                "check it with git diff, then git add it.")
      }
    } else {
      message("cred hook: ", rel, " has unstaged changes, so crd_aud_upd() was not run; ",
              "stage them, then run it.")
    }
  }

  none <- tibble::tibble(section = character(), citation_key = character(),
                         verified = character(), paraphrase = character())
  if (!in_index) return(invisible(none))
  now <- .crd_git_csv(root, paste0(":", rel))

  old <- character()
  for (ref in c("HEAD", "MERGE_HEAD")) {
    if (.crd_git_ok(root, c("rev-parse", "-q", "--verify", ref)) &&
          .crd_git_ok(root, c("cat-file", "-e", paste0(ref, ":", rel)))) {
      d <- .crd_git_csv(root, paste0(ref, ":", rel))
      old <- c(old, .crd_hook_key(d)[d$verified %in% "no_match"])
    }
  }
  block <- now$verified %in% "no_match" & !.crd_hook_key(now) %in% old
  n_na <- sum(is.na(now$verified) | now$verified == "")
  message("cred audit: ", n_na, " unverified | ", sum(block), " new no_match (staged ", rel, ")")

  out <- now[block, intersect(c("section", "citation_key", "verified", "paraphrase"),
                              names(now)), drop = FALSE]
  if (nrow(out) > 0L) {
    message(paste0("  ", out$section, ": ", out$citation_key, " -- ",
                   substr(out$paraphrase, 1L, 80L), collapse = "\n"))
    message("These claims matched no passage in their source. Review each in ",
            "crd_aud_review(\"", rel, "\"): fix a claim that is wrong, set yes, no, ",
            "corrected or context, save, and stage the CSV.")
  }
  invisible(tibble::as_tibble(out))
}

# A path relative to the repository's top level, with forward slashes and no
# leading "./"; "" for the top level itself.
.crd_hook_rel <- function(x, arg) {
  x <- gsub("\\\\", "/", x)
  if (grepl("^(/|~|[A-Za-z]:)", x)) {
    stop("`", arg, "` must be relative to the repository's top level, not ", x, ".",
         call. = FALSE)
  }
  x <- sub("^(\\./)+", "", x)
  x <- sub("/+$", "", x)
  if (identical(x, ".")) "" else x
}

.crd_hook_key <- function(d) {
  paste(d$section, d$citation_key, d$paraphrase, sep = "\r")
}

# system2() pastes its arguments into a shell command line, so every git
# call below goes through .crd_git_args(), which quotes each one: a caller
# never quotes, and a path holding a space cannot split.
.crd_git_args <- function(root, args) shQuote(c("-C", root, args))

# Run git from `root`; the output and the exit status (0L on success).
.crd_git <- function(root, args, stdout = TRUE) {
  out <- suppressWarnings(system2("git", .crd_git_args(root, args),
                                  stdout = stdout, stderr = FALSE))
  st <- attr(out, "status")
  list(out = out, status = if (is.null(st)) 0L else as.integer(st))
}

.crd_git_ok <- function(root, args) {
  st <- suppressWarnings(system2("git", .crd_git_args(root, args),
                                 stdout = FALSE, stderr = FALSE))
  identical(as.integer(st), 0L)
}

.crd_git_root <- function(dir) {
  if (!nzchar(Sys.which("git"))) stop("git is not installed.", call. = FALSE)
  chk::chk_dir(dir)
  # Quoted for the shell, a `~` would reach git unexpanded
  dir <- path.expand(dir)
  r <- .crd_git(dir, c("rev-parse", "--show-toplevel"))
  if (!identical(r$status, 0L) || length(r$out) != 1L) {
    stop(dir, " is not inside a git repository.", call. = FALSE)
  }
  r$out
}

# Paths staged for this commit, NUL-separated so git quotes none of them;
# a rename is listed as its deletion and its addition, so a chapter moved out
# of the chapter directory still counts.
.crd_git_staged <- function(root) {
  tmp <- tempfile()
  on.exit(unlink(tmp))
  st <- suppressWarnings(system2(
    "git", .crd_git_args(root, c("diff", "--cached", "--name-only", "-z", "--no-renames", "--diff-filter=ACMRD")),
    stdout = tmp, stderr = FALSE
  ))
  if (!identical(as.integer(st), 0L)) stop("git could not list the staged files.", call. = FALSE)
  raw <- readBin(tmp, "raw", file.size(tmp))
  if (length(raw) == 0L) return(character())
  parts <- split(raw, cumsum(raw == as.raw(0L)))
  out <- vapply(parts, function(p) rawToChar(p[p != as.raw(0L)]), character(1L))
  out <- out[nzchar(out)]
  Encoding(out) <- "UTF-8"
  unname(out)
}

# The audit CSV as git holds it at `spec` (":path" or "REF:path"), every
# column read as text.
.crd_git_csv <- function(root, spec) {
  tmp <- tempfile(fileext = ".csv")
  on.exit(unlink(tmp))
  st <- suppressWarnings(system2("git", .crd_git_args(root, c("show", spec)),
                                 stdout = tmp, stderr = FALSE))
  if (!identical(as.integer(st), 0L)) stop("git could not read ", spec, ".", call. = FALSE)
  d <- readr::read_csv(tmp, col_types = readr::cols(.default = readr::col_character()),
                       progress = FALSE)
  for (col in c("section", "citation_key", "verified", "paraphrase")) {
    if (!col %in% names(d)) d[[col]] <- rep(NA_character_, nrow(d))
  }
  d
}
