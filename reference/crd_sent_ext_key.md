# Extract the sentence(s) containing a specific citation key

Splits a paragraph of Rmd prose (or a single line) into sentence
fragments and returns the fragment(s) that contain `@key`. Falls back to
the full trimmed input when the extracted fragment is too short or
starts mid-sentence (lowercase first character).
[`crd_cit_ext_rmd()`](https://newgraphenvironment.github.io/cred/reference/crd_cit_ext_rmd.md)
passes whole paragraphs, with hard-wrapped lines already joined.

## Usage

``` r
crd_sent_ext_key(line, key, min_chars = 40L)
```

## Arguments

- line:

  `character(1)` a paragraph or line of Rmd prose.

- key:

  `character(1)` BBT citation key (without leading `@`).

- min_chars:

  `integer(1)` minimum fragment length before falling back to the full
  input. Default `40L`.

## Value

`character(1)` trimmed sentence fragment, or the full input when the
fragment is uninformative.

## Details

The split consumes the period between two sentences, so a sentence
followed by another is returned without its closing period.

When the key is cited in several sentences of its input, they are all
returned, joined by a space.
[`crd_cit_ext_rmd()`](https://newgraphenvironment.github.io/cred/reference/crd_cit_ext_rmd.md)
gives each sentence a row of its own instead; this joined form is what
cred 0.11 to 0.13 wrote for a paragraph, and
[`crd_aud_upd()`](https://newgraphenvironment.github.io/cred/reference/crd_aud_upd.md)
uses it to recognise such a row in an older audit.

**Split rules** (applied outside `[...]` citation bracket groups):

- `. [Capital]` — period followed by a capital letter, excluding common
  abbreviations (`et al.`, `Dr.`, `Mr.`, `St.`).

- `. @key` — period followed by a narrative citation, so that sentences
  of the form `@author documented...` are correctly isolated.

The lookahead `(?![^[]*\])` prevents splitting inside `[@k1; @k2]` by
checking that a `]` is not reachable without first crossing a `[`.

## Examples

``` r
line <- paste(
  "@smith2020 documented X; @jones2021 confirmed Y.",
  "@brown2022 extended the finding."
)
crd_sent_ext_key(line, "jones2021")
#> [1] "@smith2020 documented X; @jones2021 confirmed Y."
crd_sent_ext_key(line, "brown2022")
#> [1] "@smith2020 documented X; @jones2021 confirmed Y. @brown2022 extended the finding."
```
