# Extract citations with paraphrase context from an Rmd file

Reads an Rmd file, strips code chunks, joins each paragraph's lines,
then finds every `@citekey` occurrence and returns the surrounding
sentence as a paraphrase. Joining first means a sentence hard-wrapped
over several lines is returned whole, not as the one line the key sits
on.

## Usage

``` r
crd_cit_ext_rmd(rmd_file, min_key_chars = 8L)
```

## Arguments

- rmd_file:

  `character(1)` path to an `.Rmd` file.

- min_key_chars:

  `integer(1)` minimum citation key length to keep. Shorter matches are
  likely false positives (e.g. stray `@r`). Default `8L`.

## Value

A [tibble](https://tibble.tidyverse.org/reference/tibble.html) with
columns `line_num` (`integer`, the line of the key's first occurrence in
its sentence), `citation_key` (`character`), `paraphrase` (`character`).

## Details

A paragraph is a run of non-blank lines, read as pandoc reads it. A
blank line, a code chunk, a horizontal rule or a fenced div's fence
(`:::`) ends one. A heading or table row after a blank line is a block
of its own; a list or blockquote after a blank line starts a block, each
list item its own, and a blockquote's lines are joined without their `>`
markers. In the middle of a paragraph none of these markers starts
anything, so a wrapped line that opens with `2019. ` or `> 5` stays in
its sentence. A leading YAML front matter block is skipped.

Each paragraph is split into sentences by the rules
[`crd_sent_ext_key()`](https://newgraphenvironment.github.io/cred/reference/crd_sent_ext_key.md)
uses, and each (sentence, key) gives one row, so a key cited in two
sentences of one paragraph gets a row for each, checked on its own. Rows
come in sentence order, then in the order the keys appear in the
sentence. A sentence too short to stand alone (under 40 characters, or
starting lower-case or with markup) gives the whole paragraph instead,
the same text for every key it cites; two such sentences of one key are
one row.

## Examples

``` r
rmd <- tempfile(fileext = ".Rmd")
writeLines(c(
  "Beaver dams raise summer water tables and slow",
  "the flow of small streams [@jones2019BeaverEcology]."
), rmd)
crd_cit_ext_rmd(rmd)
#> # A tibble: 1 × 3
#>   line_num citation_key           paraphrase                                    
#>      <int> <chr>                  <chr>                                         
#> 1        2 jones2019BeaverEcology Beaver dams raise summer water tables and slo…
```
