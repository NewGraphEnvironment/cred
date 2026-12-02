# Write a citation audit CSV scaffold from a directory of Rmd files

Scans all chapter Rmd files (those beginning with four digits), extracts
every inline citation with paraphrase context, and writes a CSV with
blank columns for manual verification. Each row is one (sentence, key),
as
[`crd_cit_ext_rmd()`](https://newgraphenvironment.github.io/cred/reference/crd_cit_ext_rmd.md)
returns them: a key cited in two sentences of a paragraph gets two rows.

## Usage

``` r
crd_aud_write(
  rmd_dir = ".",
  out_file = "citation_audit.csv",
  pattern = "^[0-9]{4}-.*\\.Rmd$",
  exclude = "(references|session-info|report-change-log)"
)
```

## Arguments

- rmd_dir:

  `character(1)` directory containing Rmd files. Default `"."`.

- out_file:

  `character(1)` path for the output CSV. Default
  `"citation_audit.csv"`.

- pattern:

  `character(1)` regex to select chapter files. Default
  `"^[0-9]{4}-.*\\.Rmd$"`, bookdown's numbered chapters. For Quarto
  chapters use `"^[0-9]{4}-.*\\.qmd$"`: a chapter's number orders it,
  and Quarto's cross-references (`@sec-x`, `@fig-x`) are not read as
  citations.

- exclude:

  `character(1)` regex for files to skip. Default skips references,
  session-info, and change-log chapters.

## Value

Invisibly returns the written
[tibble](https://tibble.tidyverse.org/reference/tibble.html).

## Details

Rows that share one claim, a sentence citing several sources such as
`[@a; @b; @c]`, share a `claim_group`: an integer numbered in document
order, one per `(section, paraphrase)`, so the claim can be reviewed
once against each of its sources.
[`crd_aud_upd()`](https://newgraphenvironment.github.io/cred/reference/crd_aud_upd.md)
keeps the numbers stable.

## Examples

``` r
if (FALSE) { # \dontrun{
crd_aud_write(rmd_dir = ".", out_file = "background/citation_audit.csv")
} # }
```
