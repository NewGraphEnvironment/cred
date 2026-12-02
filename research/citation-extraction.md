# Which citations the audit reads, against what pandoc renders

**Verified:** 2026-12-01 · **Issues:** #72, #73 (move 7, #77) · **Produced by:**
`data-raw/citation_compare-pandoc.R` over five bookdown reports (106 chapter files), and
the oracle test in `tests/testthat/test-rmd.R`; pandoc 3.9.0.2, reading
`markdown+autolink_bare_uris+tex_math_single_backslash` (rmarkdown's reader).

## The question

The audit finds citations with a regular expression, `@([A-Za-z][A-Za-z0-9_:./-]+)`, in
`.para_keys()` (`R/rmd.R`), with trailing punctuation cut and keys under 8 characters
dropped. pandoc renders the document, so a key pandoc reads as a `Cite` element is one
the reader sees cited. Where the two disagree, the audit either misses a claim's citation
or audits a citation the document does not show.

## What was measured

Five real bookdown reports, 106 chapter files. Each file's code chunks were stripped as
the audit strips them, and the keys compared as multisets, file by file: what the audit
reads against `pandoc --to json`'s `Cite` elements.

- Before #72: the regex read 778 keys and pandoc 774. All 4 extra keys were one form, a
  citation inside an HTML comment (`<!-- ... [@key] -->`), which pandoc renders as
  nothing: 2 keys, each in 2 files.
- After #72, which leaves out keys inside a comment: 774 and 774, no disagreement.

No other form differed in real text. The forms below occur 0 times in the 106 files.

## Forms the audit reads as pandoc does

Narrative `@key` and bracketed `[@a; @b]`; suppress-author `[-@key]`; locators
(`[@key, p. 4]`, `[@key, ch. 2]`); prefixes and suffixes (`[see @key, pp. 33-35 and
passim]`); a key with an inner `.` (`@smith2020Salmon.Habitat.` reads as
`smith2020Salmon.Habitat`); a trailing `:` inside brackets; an `@handle` in prose, which
pandoc also reads as a citation; and bookdown's `\@ref(fig:x)`, which neither reads.

## HTML comments

pandoc's rule, measured case by case (the oracle test holds each case):

- A comment runs from `<!--` to the first `-->` after it.
- In a top-level paragraph it runs on across lines and blank lines, even when the `<!--`
  sits mid-paragraph.
- pandoc parses a list item, a blockquote, a heading, a table row and a footnote on its
  own, so a comment that opens in one must close in it. Otherwise its `<!--` is text and
  the citations after it are rendered. The common case is wrapping list items in a
  comment with no blank line before it: pandoc renders them all.
- A `-->` with no `<!--` before it is text, as are an `<!--` that never closes and one
  escaped by an odd number of backslashes.

The audit applies this to the document after code chunks and YAML front matter are
blanked, so a `<!--` inside an R string opens nothing. The containers are the blocks
`.rmd_paragraphs()` finds; a paragraph continuing a list item after a blank line is read
as top-level.

A key inside a comment is masked, not deleted with the comment: the paragraph's text,
and so the paraphrase of every rendered citation sharing it, stays as written, and
`crd_aud_upd()`'s exact join keeps their reviews. A commented citation's own row leaves
an older audit at its next update, by the update's usual rules for a citation no longer
in the text.

## Forms the audit reads differently, left until a document needs them

Decided by the owner on 2026-12-01 for the first six, and the rest found in review in the
same class: none occurs in real chapters, so each waits for a document that has one. The oracle test asserts each still differs, so a change on either
side shows.

| form | example | the audit | pandoc |
|---|---|---|---|
| email address | `someone.else@example.org` | reads `example.org` | no citation |
| URL | `https://example.org/@key` | reads `key` | no citation |
| escaped `@` | `\@key` | reads `key` | no citation |
| inline code | `` `@key` `` | reads `key` | no citation |
| braced key | `@{key}` | reads nothing | reads `key` |
| short key | `[@doe2021]` | drops it (`min_key_chars = 8`) | reads `doe2021` |
| `<!--` in code the audit does not blank | `` `<!--` `` in inline code, a `~~~` block or an indented code block | masks every key up to the next `-->` | reads them |
| `<!--` in math or an autolink | `$a <!-- b$`, `<http://x.org/<!-->` | masks every key up to the next `-->` | reads them |
| comment closed early | `<!-->`, `<!--->` | masks every key up to the next `-->` | closes at once |

The short key and the last three rows miss a rendered citation silently. A short key is
dropped; `min_key_chars` is an argument, so a document with short keys lowers it. In the
other three an `<!--` pandoc prints as text (outside a ```` ``` ```` chunk, which the
audit blanks) opens a mask that runs to the next `-->`, which can be paragraphs later. An escaped `\<!--` is text to the audit as to pandoc.

## Quarto cross-references

Quarto writes a cross-reference as `@<type>-<label>` (`@sec-habitat`, `@fig-temp`). pandoc
reads it as a `Cite`, and Quarto's own filter turns it into a cross-reference, so the skip
is Quarto's rule, not pandoc's. In a `.qmd` (any case), the audit skips a key that starts
with one of Quarto's types and a `-`, in any case of the type, as Quarto's `refType()`
lower-cases it (`@Fig-temp` opens a sentence); an `.Rmd` keeps every key, so a real citation key
that starts that way is still read there, and an `.Rmd` audit's rows do not change.

The types are Quarto 1.4.553's `valid_ref_types()` (its `share/filters/main.lua`): the
theorem types `thm`, `lem`, `cor`, `prp`, `cnj`, `def`, `exm`, `exr`; the crossref
categories `fig`, `tbl`, `lst`, the callouts `nte`, `wrn`, `cau`, `tip`, `imp`, and `prf`,
`rem`, `sol`; and `eq`, `sec`. Lists written from memory (the issue's, and this move's
plan) carried `alg`, which 1.4.553 does not know, and missed `prf`. Custom types declared
under `crossref: custom` are not skipped.

A Quarto chapter is ordered and named by its number, `0100-habitat.qmd` as
`0100-habitat.Rmd` is. A Quarto book ordered by `_quarto.yml` with unnumbered files
(`index.qmd`, `intro.qmd`) is not: its chapters get no order.
