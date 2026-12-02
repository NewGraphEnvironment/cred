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

  `character(1)` regex to select chapter files. Default
  `"^[0-9]{4}-.*\\.Rmd$"`, bookdown's numbered chapters. For Quarto
  chapters use `"^[0-9]{4}-.*\\.qmd$"`: a chapter's number orders it,
  and Quarto's cross-references (`@sec-x`, `@fig-x`) are not read as
  citations.

- exclude:

  `character(1)` regex for files to skip. Default skips references,
  session-info, and change-log chapters.

- min_similarity:

  `numeric(1)` minimum token-overlap score (0–1) for fuzzy matching when
  a paraphrase changes between updates. Rows that fail the exact join
  are matched to existing rows with the same `(section, citation_key)`
  by token similarity. Only rows no other match claimed take part, and
  only single claims: an existing row holding one sentence that cites
  the key once, and a new sentence that stands alone (one too short to
  stand alone never inherits this way). Which claim a row holding more
  made (a paragraph, a joined pair of sentences, a sentence citing the
  key twice) cannot be told from its words, so such a row is never
  matched by similarity, and its review is named. Each new sentence
  takes the existing row it fits best, or nothing when that row is
  unreviewed or already taken, when two rows fit it equally, or when a
  row holding more than one claim fits it as well without holding that
  row's text (its own old row was the wider one). A reviewed row that
  several edited sentences want goes to none of them, and a warning
  names it. Set to `1` to disable fuzzy matching. Default `0.4`.

## Value

Invisibly returns the updated
[tibble](https://tibble.tidyverse.org/reference/tibble.html).

## Details

A review (a human verdict, or notes) that no row of the updated audit
takes is named in a warning when an edited sentence resembled it but
could not take it, or when its row held more than one claim and its key
is still cited in the section, so it can be done again; one whose
sentence is simply gone is dropped.

A claim keeps its `claim_group` number: each claim takes the number its
matched rows carried, and a new claim gets the next number above any
used before, so inserting a sentence does not renumber the rest. When
two claims would take one number (a claim split in two), the first in
document order keeps it. An audit written before `claim_group` existed
is numbered in document order.

Scores are not carried: `review_score`, `review_flag` and `group_flag`
are dropped, so run
[`crd_aud_score()`](https://newgraphenvironment.github.io/cred/reference/crd_aud_score.md)
after an update.

An audit written by cred before 0.14.0 holds one row for a key cited in
several sentences of a paragraph, where each sentence now has its own
row. On its first update each sentence takes over that row by its exact
text (nothing is matched fuzzily here either). A `yes` goes to each
sentence, with its quote and page, when every old row holding the
sentence says `yes`, the sentence stands alone (one too short falls back
to its paragraph, which can hold sentences the reviewer never saw in the
claim), and no old row holds a piece of it on its own; a `no`,
`corrected` or `context`, or a `yes` failing those tests, does not say
which sentence it was about, so the row is left unreviewed and a warning
names the review. Notes and `claim_type` go to each sentence, and a
machine verdict is cleared for
[`crd_aud_verify_all()`](https://newgraphenvironment.github.io/cred/reference/crd_aud_verify_all.md)
to redo. Run this update before editing the Rmd: a sentence edited since
cannot be recognised, and its review is named instead.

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
