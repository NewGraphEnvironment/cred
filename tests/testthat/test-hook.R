# crd_hook_install() and crd_hook_check(): the pre-commit hook (#3). Each test
# builds its own git repository in a temp directory.

skip_if_no_git <- function() {
  testthat::skip_if(!nzchar(Sys.which("git")), "git not installed")
}

# Git sees none of this machine's configuration (a global core.hooksPath
# would send the install tests into the real hooks directory, a global
# commit.gpgsign would hang) and commits under a fixed identity.
local_git_env <- function(env = parent.frame()) {
  withr::local_envvar(c(
    GIT_CONFIG_GLOBAL = nullfile(), GIT_CONFIG_NOSYSTEM = "1",
    # git before 2.32 ignores GIT_CONFIG_GLOBAL and reads ~/.gitconfig
    HOME = withr::local_tempdir(.local_envir = env),
    XDG_CONFIG_HOME = withr::local_tempdir(.local_envir = env),
    GIT_AUTHOR_NAME = "Tester", GIT_AUTHOR_EMAIL = "tester@example.org",
    GIT_COMMITTER_NAME = "Tester", GIT_COMMITTER_EMAIL = "tester@example.org",
    GIT_DIR = NA, GIT_INDEX_FILE = NA, GIT_WORK_TREE = NA
  ), .local_envir = env)
}

# Run git in `repo`, failing the test on a non-zero exit.
git_in <- function(repo, ...) {
  out <- suppressWarnings(system2("git", c("-C", shQuote(repo), ...),
                                  stdout = TRUE, stderr = TRUE))
  st <- attr(out, "status")
  if (!is.null(st) && st != 0L) stop("git ", paste(c(...), collapse = " "), ": ", paste(out, collapse = "\n"))
  out
}

# A repository with one chapter and its audit at qa/citation_audit.csv, the
# audit's verdicts set from `verified` (one per row, in document order).
# Nothing is staged or committed.
local_hook_repo <- function(verified = c(NA, NA), env = parent.frame()) {
  local_git_env(env)
  repo <- withr::local_tempdir("hookrepo_", .local_envir = env)
  git_in(repo, "init", "-q")
  writeLines(c(
    "# Habitat",
    "",
    "Of 1,200 crossings assessed, 38% were barriers to adult chinook [@smith2020SalmonHabitat].",
    "",
    "The Pacific Salmon Treaty allocates harvest between two countries [@smith2020SalmonHabitat]."
  ), file.path(repo, "0100-habitat.Rmd"))
  dir.create(file.path(repo, "qa"))
  csv <- file.path(repo, "qa", "citation_audit.csv")
  suppressMessages(crd_aud_write(rmd_dir = repo, out_file = csv))
  set_verified(repo, verified)
  repo
}

set_verified <- function(repo, verified) {
  csv <- file.path(repo, "qa", "citation_audit.csv")
  d <- readr::read_csv(csv, show_col_types = FALSE, col_types = readr::cols(.default = "c"))
  d$verified <- verified
  readr::write_csv(d, csv, na = "")
}

commit_all <- function(repo, msg = "step") {
  git_in(repo, "add", "-A")
  git_in(repo, "commit", "-q", "--no-verify", "-m", shQuote(msg))
}

check <- function(repo) {
  suppressMessages(crd_hook_check("qa/citation_audit.csv", repo_dir = repo))
}

# --- crd_hook_check() --------------------------------------------------------

test_that("a staged no_match row new to this commit blocks", {
  skip_if_no_git()
  repo <- local_hook_repo(c("auto", NA))
  commit_all(repo)
  set_verified(repo, c("auto", "no_match"))
  git_in(repo, "add", "qa/citation_audit.csv")
  out <- check(repo)
  expect_equal(nrow(out), 1L)
  expect_match(out$paraphrase, "Pacific Salmon Treaty")
})

test_that("a row that was auto and is now no_match counts as new", {
  skip_if_no_git()
  repo <- local_hook_repo(c("auto", "auto"))
  commit_all(repo)
  set_verified(repo, c("auto", "no_match"))
  git_in(repo, "add", "qa/citation_audit.csv")
  expect_equal(nrow(check(repo)), 1L)
})

test_that("a no_match row already in HEAD does not block", {
  skip_if_no_git()
  repo <- local_hook_repo(c("auto", "no_match"))
  commit_all(repo)
  # A second change to the CSV, so it is staged, leaving the no_match row alone
  set_verified(repo, c("yes", "no_match"))
  git_in(repo, "add", "qa/citation_audit.csv")
  expect_equal(nrow(check(repo)), 0L)
})

test_that("a no_match row only in the unstaged working copy does not block", {
  skip_if_no_git()
  repo <- local_hook_repo(c("auto", NA))
  commit_all(repo)
  set_verified(repo, c("auto", "no_match"))
  expect_equal(nrow(check(repo)), 0L)
})

test_that("with no audit in HEAD, every staged no_match row is new", {
  skip_if_no_git()
  repo <- local_hook_repo(c("no_match", "no_match"))
  git_in(repo, "add", "-A")
  expect_equal(nrow(check(repo)), 2L)
})

test_that("an existing commit without the audit treats every staged no_match as new", {
  skip_if_no_git()
  repo <- local_hook_repo(c("no_match", "auto"))
  git_in(repo, "add", "0100-habitat.Rmd")
  git_in(repo, "commit", "-q", "--no-verify", "-m", "chapter")
  git_in(repo, "add", "qa/citation_audit.csv")
  expect_equal(nrow(check(repo)), 1L)
})

test_that("a person's no does not block", {
  skip_if_no_git()
  repo <- local_hook_repo(c("auto", "no_match"))
  commit_all(repo)
  set_verified(repo, c("auto", "no"))
  git_in(repo, "add", "qa/citation_audit.csv")
  expect_equal(nrow(check(repo)), 0L)
})

test_that("an audit never added to git passes", {
  skip_if_no_git()
  repo <- local_hook_repo(c("no_match", "no_match"))
  git_in(repo, "add", "0100-habitat.Rmd")
  expect_equal(nrow(check(repo)), 0L)
})

test_that("an audit staged for deletion passes", {
  skip_if_no_git()
  repo <- local_hook_repo(c("no_match", NA))
  commit_all(repo)
  git_in(repo, "rm", "-q", "qa/citation_audit.csv")
  expect_equal(nrow(check(repo)), 0L)
})

test_that("during a merge, a no_match row from the merged branch does not block", {
  skip_if_no_git()
  repo <- local_hook_repo(c("auto", "auto"))
  commit_all(repo)
  main <- git_in(repo, "rev-parse", "--abbrev-ref", "HEAD")
  git_in(repo, "checkout", "-q", "-b", "other")
  set_verified(repo, c("auto", "no_match"))
  commit_all(repo, "other")
  git_in(repo, "checkout", "-q", main)
  writeLines("notes", file.path(repo, "notes.txt"))
  commit_all(repo, "main")
  git_in(repo, "merge", "--no-commit", "--no-ff", "-q", "other")
  expect_equal(nrow(check(repo)), 0L)
})

test_that("an absolute audit path is refused", {
  skip_if_no_git()
  repo <- local_hook_repo()
  expect_error(crd_hook_check(file.path(repo, "qa", "citation_audit.csv"), repo_dir = repo),
               "relative")
  expect_error(crd_hook_install(repo, audit_csv = "/qa/citation_audit.csv"), "relative")
})

test_that("an audit path and a repository path holding spaces still block", {
  skip_if_no_git()
  local_git_env()
  parent <- withr::local_tempdir("with space ")
  repo <- file.path(parent, "my report")
  dir.create(file.path(repo, "q a"), recursive = TRUE)
  git_in(repo, "init", "-q")
  writeLines(c("section,citation_key,verified,paraphrase",
               "0100-a.Rmd,smith2020,no_match,The treaty allocates harvest."),
             file.path(repo, "q a", "citation audit.csv"))
  git_in(repo, "add", "-A")
  out <- suppressMessages(crd_hook_check("q a/citation audit.csv", repo_dir = repo))
  expect_equal(nrow(out), 1L)
})

test_that("no audit CSV, staged or on disk, passes", {
  skip_if_no_git()
  repo <- local_hook_repo()
  unlink(file.path(repo, "qa"), recursive = TRUE)
  git_in(repo, "add", "-A")
  expect_equal(nrow(check(repo)), 0L)
})

test_that("a staged chapter runs crd_aud_upd() on the working CSV and leaves it unstaged", {
  skip_if_no_git()
  repo <- local_hook_repo(c("yes", "no_match"))
  commit_all(repo)
  cat("\nRoad density is a common metric of watershed disturbance [@jones2019BeaverEcology].\n",
      file = file.path(repo, "0100-habitat.Rmd"), append = TRUE)
  git_in(repo, "add", "0100-habitat.Rmd")
  # capture_messages(): crd_aud_upd() messages first, and expect_message()
  # matches only the first message
  msgs <- capture_messages(crd_hook_check("qa/citation_audit.csv", repo_dir = repo))
  expect_true(any(grepl("git add", msgs)))
  d <- readr::read_csv(file.path(repo, "qa", "citation_audit.csv"), show_col_types = FALSE)
  expect_equal(nrow(d), 3L)
  expect_equal(d$verified[!is.na(d$verified)], c("yes", "no_match"))
  # The index still holds the committed audit, and the working copy differs
  expect_equal(git_in(repo, "diff", "--cached", "--name-only"), "0100-habitat.Rmd")
  expect_equal(git_in(repo, "diff", "--name-only"), "qa/citation_audit.csv")
})

test_that("unstaged review edits stop the update rather than risk them", {
  skip_if_no_git()
  repo <- local_hook_repo(c("auto", "no_match"))
  commit_all(repo)
  # A review saved from the app and not staged, then a chapter edit staged
  set_verified(repo, c("yes", "context"))
  before <- tools::md5sum(file.path(repo, "qa", "citation_audit.csv"))
  cat("\nRoad density is a common metric [@jones2019BeaverEcology].\n",
      file = file.path(repo, "0100-habitat.Rmd"), append = TRUE)
  git_in(repo, "add", "0100-habitat.Rmd")
  msgs <- capture_messages(crd_hook_check("qa/citation_audit.csv", repo_dir = repo))
  expect_true(any(grepl("unstaged changes", msgs)))
  expect_equal(tools::md5sum(file.path(repo, "qa", "citation_audit.csv")), before)
})

test_that("a staged chapter in a repository under a folder named like an excluded chapter updates", {
  skip_if_no_git()
  local_git_env()
  parent <- file.path(withr::local_tempdir(), "references")
  dir.create(parent)
  repo <- local_hook_repo(c("yes", NA))
  file.rename(repo, file.path(parent, "report"))
  repo <- file.path(parent, "report")
  commit_all(repo)
  cat("\nRoad density is a common metric of watershed disturbance [@jones2019BeaverEcology].\n",
      file = file.path(repo, "0100-habitat.Rmd"), append = TRUE)
  git_in(repo, "add", "0100-habitat.Rmd")
  expect_no_error(suppressMessages(check(repo)))
  d <- readr::read_csv(file.path(repo, "qa", "citation_audit.csv"), show_col_types = FALSE)
  expect_equal(nrow(d), 3L)
})

test_that("a chapter moved out of the chapter directory runs the update", {
  skip_if_no_git()
  repo <- local_hook_repo(c("yes", NA))
  commit_all(repo)
  dir.create(file.path(repo, "archive"))
  git_in(repo, "mv", "0100-habitat.Rmd", "archive/0100-habitat.Rmd")
  writeLines(c("# Intro", "", "Beaver ponds hold juvenile salmonids [@jones2019BeaverEcology]."),
             file.path(repo, "0050-intro.Rmd"))
  # The moved chapter's reviewed row goes, with crd_aud_upd()'s warning
  msgs <- suppressWarnings(capture_messages(
    crd_hook_check("qa/citation_audit.csv", repo_dir = repo)
  ))
  expect_true(any(grepl("git add", msgs)))
})

test_that("moving every chapter out of the chapter directory does not block", {
  skip_if_no_git()
  repo <- local_hook_repo(c("yes", NA))
  commit_all(repo)
  dir.create(file.path(repo, "chapters"))
  git_in(repo, "mv", "0100-habitat.Rmd", "chapters/0100-habitat.Rmd")
  # crd_aud_upd() warns that no chapter matched, then stops
  msgs <- suppressWarnings(capture_messages(
    out <- crd_hook_check("qa/citation_audit.csv", repo_dir = repo)
  ))
  expect_equal(nrow(out), 0L)
  expect_true(any(grepl("could not run", msgs)))
})

test_that("an unstaged chapter edit does not run the update", {
  skip_if_no_git()
  repo <- local_hook_repo(c("yes", NA))
  commit_all(repo)
  cat("\nRoad density is a common metric [@jones2019BeaverEcology].\n",
      file = file.path(repo, "0100-habitat.Rmd"), append = TRUE)
  check(repo)
  expect_equal(git_in(repo, "diff", "--name-only"), "0100-habitat.Rmd")
})

test_that("the summary line counts unverified and new no_match rows", {
  skip_if_no_git()
  repo <- local_hook_repo(c(NA, NA))
  commit_all(repo)
  set_verified(repo, c(NA, "no_match"))
  git_in(repo, "add", "qa/citation_audit.csv")
  msgs <- capture_messages(crd_hook_check("qa/citation_audit.csv", repo_dir = repo))
  expect_true(any(grepl("cred audit: 1 unverified | 1 new no_match", msgs, fixed = TRUE)))
})

# --- crd_hook_install() ------------------------------------------------------

test_that("install records this R's Rscript as the fallback", {
  skip_if_no_git()
  repo <- local_hook_repo()
  dest <- suppressMessages(crd_hook_install(repo))
  expect_equal(grep("^RSCRIPT_FALLBACK=", readLines(dest), value = TRUE),
               paste0("RSCRIPT_FALLBACK='", file.path(R.home("bin"), "Rscript"), "'"))
  expect_false(any(grepl("\r", readLines(dest))))
})

test_that("install writes an executable hook with the audit path", {
  skip_if_no_git()
  repo <- local_hook_repo()
  dest <- suppressMessages(crd_hook_install(repo, audit_csv = "report/qa/audit.csv"))
  expect_true(file.exists(dest))
  expect_equal(normalizePath(dirname(dest)), normalizePath(file.path(repo, ".git", "hooks")))
  expect_equal(unname(file.access(dest, 1L)), 0L)
  lines <- readLines(dest)
  expect_equal(grep("^AUDIT_CSV=", lines, value = TRUE), "AUDIT_CSV='report/qa/audit.csv'")
})

test_that("install defaults to qa/citation_audit.csv", {
  skip_if_no_git()
  repo <- local_hook_repo()
  dest <- suppressMessages(crd_hook_install(repo))
  expect_equal(grep("^AUDIT_CSV=", readLines(dest), value = TRUE),
               "AUDIT_CSV='qa/citation_audit.csv'")
})

test_that("install refuses an existing hook unless overwrite = TRUE", {
  skip_if_no_git()
  repo <- local_hook_repo()
  dest <- file.path(repo, ".git", "hooks", "pre-commit")
  dir.create(dirname(dest), showWarnings = FALSE)
  writeLines("#!/bin/sh\necho mine", dest)
  expect_error(crd_hook_install(repo), "already")
  expect_equal(readLines(dest)[2], "echo mine")
  suppressMessages(crd_hook_install(repo, overwrite = TRUE))
  expect_true(any(grepl("crd_hook_check", readLines(dest))))
})

test_that("install honours core.hooksPath", {
  skip_if_no_git()
  repo <- local_hook_repo()
  git_in(repo, "config", "core.hooksPath", "githooks")
  dest <- suppressMessages(crd_hook_install(repo))
  expect_equal(normalizePath(dest), normalizePath(file.path(repo, "githooks", "pre-commit")))
})

test_that("install refuses a path the hook could not quote", {
  skip_if_no_git()
  repo <- local_hook_repo()
  expect_error(crd_hook_install(repo, audit_csv = "qa/it's.csv"), "quote")
  expect_error(crd_hook_install(repo, audit_csv = "qa/a\nb.csv"), "newline")
  expect_false(file.exists(file.path(repo, ".git", "hooks", "pre-commit")))
})

test_that("install refuses an invalid regex, and writes exclude", {
  skip_if_no_git()
  repo <- local_hook_repo()
  expect_error(crd_hook_install(repo, pattern = "["), "regular expression")
  expect_error(crd_hook_install(repo, exclude = "("), "regular expression")
  expect_false(file.exists(file.path(repo, ".git", "hooks", "pre-commit")))
  dest <- suppressMessages(crd_hook_install(repo, exclude = "appendix"))
  expect_equal(grep("^EXCLUDE=", readLines(dest), value = TRUE), "EXCLUDE='appendix'")
})

test_that("the check's update uses the exclude it is given", {
  skip_if_no_git()
  repo <- local_hook_repo(c("yes", NA))
  file.rename(file.path(repo, "0100-habitat.Rmd"), file.path(repo, "0100-references-habitat.Rmd"))
  csv <- file.path(repo, "qa", "citation_audit.csv")
  suppressMessages(crd_aud_write(rmd_dir = repo, out_file = csv, exclude = "^$"))
  set_verified(repo, c("yes", NA))
  commit_all(repo)
  cat("\nRoad density is a common metric of watershed disturbance [@jones2019BeaverEcology].\n",
      file = file.path(repo, "0100-references-habitat.Rmd"), append = TRUE)
  git_in(repo, "add", "-A")
  suppressMessages(crd_hook_check("qa/citation_audit.csv", repo_dir = repo, exclude = "^$"))
  d <- readr::read_csv(csv, show_col_types = FALSE)
  expect_equal(nrow(d), 3L)
  expect_true("yes" %in% d$verified)
})

test_that("install refuses a directory that is not a git repository", {
  skip_if_no_git()
  d <- withr::local_tempdir()
  expect_error(crd_hook_install(d), "git repository")
})

# --- the shell hook ----------------------------------------------------------

# A PATH holding only git and, if given, a fake Rscript: the hook's shell
# builtins need nothing else.
local_fake_path <- function(rscript = NULL, env = parent.frame()) {
  bin <- withr::local_tempdir("bin_", .local_envir = env)
  file.symlink(Sys.which("git"), file.path(bin, "git"))
  if (!is.null(rscript)) {
    writeLines(c("#!/bin/sh", rscript), file.path(bin, "Rscript"))
    Sys.chmod(file.path(bin, "Rscript"), "0755")
  }
  bin
}

run_hook <- function(repo, path) {
  hook <- file.path(repo, ".git", "hooks", "pre-commit")
  out <- withr::with_envvar(
    c(PATH = path),
    suppressWarnings(system2("/bin/sh", shQuote(hook), stdout = TRUE, stderr = TRUE))
  )
  list(status = if (is.null(attr(out, "status"))) 0L else attr(out, "status"),
       out = out)
}

test_that("the hook passes, saying so, when Rscript is not found", {
  skip_if_no_git()
  skip_on_os("windows")
  repo <- local_hook_repo()
  suppressMessages(crd_hook_install(repo))
  hook <- file.path(repo, ".git", "hooks", "pre-commit")
  lines <- readLines(hook)
  lines[grepl("^RSCRIPT_FALLBACK=", lines)] <- "RSCRIPT_FALLBACK=''"
  writeLines(lines, hook)
  r <- run_hook(repo, local_fake_path())
  expect_equal(r$status, 0L)
  expect_match(paste(r$out, collapse = "\n"), "Rscript not found")
})

test_that("the hook passes, saying so, when cred cannot be loaded", {
  skip_if_no_git()
  skip_on_os("windows")
  repo <- local_hook_repo()
  suppressMessages(crd_hook_install(repo))
  r <- run_hook(repo, local_fake_path("exit 3"))
  expect_equal(r$status, 0L)
  expect_match(paste(r$out, collapse = "\n"), "not checked")
})

test_that("the hook passes the check's failure to git, with the bypass", {
  skip_if_no_git()
  skip_on_os("windows")
  repo <- local_hook_repo()
  suppressMessages(crd_hook_install(repo))
  # The availability probe succeeds; the check itself fails
  r <- run_hook(repo, local_fake_path('case "$*" in *requireNamespace*) exit 0 ;; esac; exit 1'))
  expect_equal(r$status, 1L)
  expect_match(paste(r$out, collapse = "\n"), "--no-verify")
})

test_that("the installed hook blocks a real commit carrying a new no_match row", {
  skip_if_no_git()
  skip_on_os("windows")
  # The hook runs the installed cred, which is the code under test only under
  # R CMD check, or after installing this branch.
  # Read the installed copy's NAMESPACE: under devtools::test() the loaded
  # namespace is the source tree, which the hook's Rscript never sees.
  installed <- find.package("cred", lib.loc = .libPaths(), quiet = TRUE)
  skip_if_not(
    length(installed) == 1L &&
      any(grepl("crd_hook_check", readLines(file.path(installed, "NAMESPACE")))),
    "installed cred has no crd_hook_check()"
  )
  # The hook's Rscript must be this R's and see this process's libraries:
  # R CMD check puts first on PATH an Rscript that refuses to run unqualified,
  # and callr sets library paths in a profile a child does not read.
  withr::local_envvar(
    R_TESTS = "",
    R_LIBS = paste(.libPaths(), collapse = .Platform$path.sep),
    PATH = paste(R.home("bin"), Sys.getenv("PATH"), sep = .Platform$path.sep)
  )
  repo <- local_hook_repo(c("auto", NA))
  commit_all(repo)
  suppressMessages(crd_hook_install(repo))
  set_verified(repo, c("auto", "no_match"))
  # commit -a: the hook reads the temporary index git builds for it
  out <- suppressWarnings(system2("git", c("-C", shQuote(repo), "commit", "-a", "-q", "-m", "blocked"),
                                  stdout = TRUE, stderr = TRUE))
  expect_equal(attr(out, "status"), 1L)
  expect_match(paste(out, collapse = "\n"), "new no_match")
  git_in(repo, "add", "qa/citation_audit.csv")
  out <- suppressWarnings(system2("git", c("-C", shQuote(repo), "commit", "-q", "-m", "blocked"),
                                  stdout = TRUE, stderr = TRUE))
  expect_equal(attr(out, "status"), 1L)
  expect_match(paste(out, collapse = "\n"), "new no_match")
  set_verified(repo, c("auto", "context"))
  git_in(repo, "add", "qa/citation_audit.csv")
  out <- suppressWarnings(system2("git", c("-C", shQuote(repo), "commit", "-q", "-m", "fixed"),
                                  stdout = TRUE, stderr = TRUE))
  expect_null(attr(out, "status"))
})
