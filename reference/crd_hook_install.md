# Install the cred pre-commit hook in a report's git repository

Copies the hook that ships with cred into the repository's hooks
directory, so every `git commit` runs
[`crd_hook_check()`](https://newgraphenvironment.github.io/cred/reference/crd_hook_check.md)
first. The hook stops a commit whose staged audit CSV holds a claim that
turned `no_match` in this commit, and reports how many staged rows are
still unverified. See
[`crd_hook_check()`](https://newgraphenvironment.github.io/cred/reference/crd_hook_check.md)
for exactly what it checks.

## Usage

``` r
crd_hook_install(
  repo_dir = ".",
  audit_csv = "qa/citation_audit.csv",
  rmd_dir = ".",
  pattern = .crd_hook_pattern,
  exclude = .crd_hook_exclude,
  overwrite = FALSE
)
```

## Arguments

- repo_dir:

  `character(1)` a directory inside the repository. Default `"."`.

- audit_csv:

  `character(1)` the audit CSV, relative to the repository's top level.
  Default `"qa/citation_audit.csv"`.

- rmd_dir:

  `character(1)` the directory holding the chapter files, relative to
  the top level. Default `"."`.

- pattern:

  `character(1)` regex selecting chapter files, as for
  [`crd_aud_upd()`](https://newgraphenvironment.github.io/cred/reference/crd_aud_upd.md).
  Default bookdown's numbered chapters; Quarto's are
  `"^[0-9]{4}-.*\\.qmd$"`.

- exclude:

  `character(1)` regex for chapter files to leave out, as for
  [`crd_aud_upd()`](https://newgraphenvironment.github.io/cred/reference/crd_aud_upd.md),
  whose default it takes. Give the hook the value your own
  [`crd_aud_upd()`](https://newgraphenvironment.github.io/cred/reference/crd_aud_upd.md)
  calls use, or its update drops the rows of the chapters they keep.

- overwrite:

  `logical(1)` replace an existing `pre-commit` hook. Default `FALSE`.

## Value

Invisibly, the path of the installed hook.

## Details

The audit CSV path, the chapter directory, `pattern` and `exclude` are
written into the hook, as is the path of this R's `Rscript`, which the
hook uses when `Rscript` is not on the `PATH` a git client gives it.

**Limitations.**

- `git commit --no-verify` skips the hook, for one commit.

- The hook does not run
  [`crd_aud_verify_all()`](https://newgraphenvironment.github.io/cred/reference/crd_aud_verify_all.md),
  which is too slow for a commit: run it in the session.

- Without `Rscript`, or without a cred that has
  [`crd_hook_check()`](https://newgraphenvironment.github.io/cred/reference/crd_hook_check.md),
  the hook prints one line and lets the commit through, so a shared
  repository does not block collaborators who do not use R.

- `Rscript` runs without `--vanilla`, so a project's `.Rprofile` (renv,
  for example) runs on every commit, and puts the project's library
  first.

- With `git commit --amend`, a `no_match` row the amended commit
  introduced is already in `HEAD`, so it does not block.

- Hooks live in the repository's shared hooks directory, so one install
  covers every worktree of it.

To call the check from a hook you already have (the pre-commit
framework, husky), add this line to it instead of installing:

    Rscript -e 'quit(status = nrow(cred::crd_hook_check("qa/citation_audit.csv")) > 0L)'

## See also

[`crd_hook_check()`](https://newgraphenvironment.github.io/cred/reference/crd_hook_check.md),
which the hook runs.

## Examples

``` r
if (nzchar(Sys.which("git"))) {
  repo <- tempfile("report_")
  dir.create(repo)
  system2("git", c("init", "-q", shQuote(repo)))
  # Keeps this example inside the temporary repository even where a global
  # core.hooksPath is set
  system2("git", c("-C", shQuote(repo), "config", "core.hooksPath", ".git/hooks"))

  hook <- crd_hook_install(repo)
  grep("^AUDIT_CSV=", readLines(hook), value = TRUE)
  unlink(repo, recursive = TRUE)
}
#> Installed the cred pre-commit hook at /tmp/Rtmp1lApr5/report_1a861ecd05b3/.git/hooks/pre-commit; it checks qa/citation_audit.csv. Every worktree of this repository shares it.
```
