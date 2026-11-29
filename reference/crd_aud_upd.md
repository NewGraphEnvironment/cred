# Update an existing audit CSV preserving manual columns

Re-extracts citations from Rmd files and merges with an existing audit
CSV, preserving any manually filled `quote`, `claim_type`,
`page_or_section`, `verified`, and `notes` values. New rows are appended
with blank manual columns; rows no longer present in the Rmd are
dropped.

## Usage

``` r
crd_aud_upd(
  out_file = "citation_audit.csv",
  rmd_dir = ".",
  pattern = "^[0-9]{4}-.*\\.Rmd$",
  exclude = "(references|session-info|report-change-log)",
  min_similarity = 0.4
)
```

## Arguments

- out_file:

  `character(1)` path to the existing audit CSV.

- rmd_dir:

  `character(1)` directory containing Rmd files. Default `"."`.

- pattern:

  `character(1)` regex to select Rmd files. Default
  `"^[0-9]{4}-.*\\.Rmd$"`.

- exclude:

  `character(1)` regex for files to skip. Default skips references,
  session-info, and change-log chapters.

- min_similarity:

  `numeric(1)` minimum token-overlap score (0–1) for fuzzy matching when
  a paraphrase changes between updates. Rows that fail the exact join
  are matched to existing rows with the same `(section, citation_key)`
  by token similarity. Only rows no other match claimed take part. Each
  takes the existing row it fits best, or nothing when that row is
  unreviewed or already taken. A reviewed row that several edited
  sentences want goes to none of them, and a warning names it. Set to
  `1` to disable fuzzy matching. Default `0.4`.

## Value

Invisibly returns the updated
[tibble](https://tibble.tidyverse.org/reference/tibble.html).

## Details

A review (a human verdict, or notes) that no row of the updated audit
takes is named in a warning when an edited sentence resembled it but
could not take it, so it can be done again; one whose sentence is simply
gone is dropped.

A claim keeps its `claim_group` number: each claim takes the number its
matched rows carried, and a new claim gets the next number above any
used before, so inserting a sentence does not renumber the rest. When
two claims would take one number (a claim split in two), the first in
document order keeps it. An audit written before `claim_group` existed
is numbered in document order.

An audit written by cred before 0.11.0 (one with no `claim_group`
column) from hard-wrapped Rmd holds a row for each line a key sat on,
where the paragraph now gives one row. On its first update, each of
those lines is matched to the old row holding exactly its old text;
nothing is matched fuzzily here, so no review can move onto another
claim. The joined row takes a human verdict only when its whole sentence
or every line matched, and every old row holding one of its texts
(whichever new row took it) holds the same verdict; otherwise it is left
unreviewed with a warning. Notes are kept, and a machine verdict,
matched against a fragment, is cleared for
[`crd_aud_verify_all()`](https://newgraphenvironment.github.io/cred/reference/crd_aud_verify_all.md)
to redo. Every human review this update could not place (a line edited
since, say) is named in a warning, to be done again on the joined text.

## Examples

``` r
if (FALSE) { # \dontrun{
crd_aud_upd("background/citation_audit.csv")
} # }
```
