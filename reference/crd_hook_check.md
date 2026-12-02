# Check the staged citation audit before a commit

What the hook installed by
[`crd_hook_install()`](https://newgraphenvironment.github.io/cred/reference/crd_hook_install.md)
runs. It returns the rows that should stop the commit: rows of the
**staged** audit CSV whose `verified` is `no_match` and that were not
`no_match` in `HEAD` (or, during a merge, in `MERGE_HEAD`), matched on
`(section, citation_key, paraphrase)`. A row is `no_match` when
[`crd_aud_verify_all()`](https://newgraphenvironment.github.io/cred/reference/crd_aud_verify_all.md)
found no passage in its source scoring above the threshold. A `no_match`
already committed, and a person's `no`, do not block, so an audit's
existing debt never stops a repository from committing. With no audit in
`HEAD`, every staged `no_match` row is new. Rewording a committed
`no_match` sentence makes it a new row: where
[`crd_aud_upd()`](https://newgraphenvironment.github.io/cred/reference/crd_aud_upd.md)
carries the verdict to the reworded sentence, it blocks again until it
is reviewed; where it cannot (see its `min_similarity`), the new row is
unverified and does not block.

## Usage

``` r
crd_hook_check(
  audit_csv = "qa/citation_audit.csv",
  repo_dir = ".",
  rmd_dir = ".",
  pattern = .crd_hook_pattern,
  exclude = .crd_hook_exclude
)
```

## Arguments

- audit_csv:

  `character(1)` the audit CSV, relative to the repository's top level.
  Default `"qa/citation_audit.csv"`.

- repo_dir:

  `character(1)` a directory inside the repository. Default `"."`.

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

## Value

Invisibly, a
[tibble](https://tibble.tidyverse.org/reference/tibble.html) of the
staged rows that block the commit; zero rows when nothing does.

## Details

When a chapter file is staged (added, changed or deleted), it first runs
[`crd_aud_upd()`](https://newgraphenvironment.github.io/cred/reference/crd_aud_upd.md)
on the working copy of the CSV, so new citations get rows, and leaves
the result unstaged, to be checked with `git diff` and staged. It does
so only when the working copy matches the staged one: a review saved but
not yet staged lives only in the working copy, and an update that could
not place it would lose it. An update that cannot run (the chapters
moved out of `rmd_dir`, say) is reported and does not stop the commit.

It prints one line, counting the staged copy:
`cred audit: <n> unverified | <n> new no_match`.

## See also

[`crd_hook_install()`](https://newgraphenvironment.github.io/cred/reference/crd_hook_install.md)

## Examples

``` r
if (nzchar(Sys.which("git"))) {
  repo <- tempfile("report_")
  dir.create(file.path(repo, "qa"), recursive = TRUE)
  system2("git", c("init", "-q", shQuote(repo)))
  csv <- file.path(repo, "qa", "citation_audit.csv")
  writeLines(c(
    "section,citation_key,verified,paraphrase",
    "0100-habitat.Rmd,smith2020,no_match,The treaty allocates harvest."
  ), csv)
  system2("git", c("-C", shQuote(repo), "add", "qa/citation_audit.csv"))

  # Nothing is committed yet, so the staged no_match row is new and blocks
  crd_hook_check("qa/citation_audit.csv", repo_dir = repo)
  unlink(repo, recursive = TRUE)
}
#> cred audit: 0 unverified | 1 new no_match (staged qa/citation_audit.csv)
#>   0100-habitat.Rmd: smith2020 -- The treaty allocates harvest.
#> These claims matched no passage in their source. Review each in crd_aud_review("qa/citation_audit.csv"): fix a claim that is wrong, set yes, no, corrected or context, save, and stage the CSV.
```
