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
- After #72, which hides a key inside a comment that opens and closes on one line: 774
  and 774, no disagreement (re-run after each change to the rule).

No other form differed in real text. pandoc was given each file with its code chunks
stripped as the audit strips them, so a difference that turns on a chunk's contents is
not measured here. The forms below occur 0 times in the 106 files.

## Forms the audit reads as pandoc does

Narrative `@key` and bracketed `[@a; @b]`; suppress-author `[-@key]`; locators
(`[@key, p. 4]`, `[@key, ch. 2]`); prefixes and suffixes (`[see @key, pp. 33-35 and
passim]`); a key with an inner `.` (`@smith2020Salmon.Habitat.` reads as
`smith2020Salmon.Habitat`); a trailing `:` inside brackets; an `@handle` in prose, which
pandoc also reads as a citation; and bookdown's `\@ref(fig:x)`, which neither reads.

## HTML comments

pandoc's rule depends on the block a comment sits in, measured case by case: a comment runs
from `<!--` to the first `-->`; in a top-level paragraph it runs on across lines and blank
lines, even from mid-paragraph; a list item, blockquote, heading, table row or footnote
keeps it, so one that opens there and closes outside is text and the citations after it
render; in a block pandoc reads word for word (`~~~` code, `<script>`, raw LaTeX, a
multiline table cell) an `<!--` is text; `<!-->` and `<!--->` are empty comments; an
`<!--` never closed, escaped by an odd number of backslashes, or followed by `--!>` or
`--`, then spaces, tabs or form feeds, then `>` before its `-->` is text (not a
vertical tab or a non-breaking space).

The audit does not parse blocks as pandoc does, so it hides a key only in a comment that
opens and closes on one line, and reads a key in a comment across lines. Two richer rules
were tried in review and each dropped rendered citations unseen: one mirroring pandoc's
containers with the line classes `.rmd_paragraphs()` knows (it misread fancy and
definition lists, simple and grid tables, a list inside a quote), and one treating an
unindented `<!--` after a blank line as a block comment (it is text inside `~~~` code,
`<script>`, raw LaTeX or a multiline table, and the mask ran on to a later `-->`). Where
the audit is unsure it errs loud, apart from the same-line forms under Silent below: a row for a citation pandoc hides costs a review, where
a missed citation costs a claim nobody checks. The real commented-out citations measured
above are all one-line comments.

This runs on the document after code chunks and YAML front matter are blanked, so a
`<!--` inside a ```` ``` ```` chunk opens nothing (a `~~~` or indented block is not
blanked).

A key inside a comment is masked, not deleted with the comment: the paragraph's text, and
so the paraphrase of every rendered citation sharing it, stays as written, and
`crd_aud_upd()`'s exact join keeps their reviews. A commented citation's own row leaves an
older audit at its next update, by the update's usual rules for a citation no longer in
the text.

## Where the audit still differs from pandoc

The oracle test in `tests/testthat/test-rmd.R` holds a case for many of the forms below,
and for each form that agrees, and fails
when one changes direction. Its comment cases probe each construct
review found able to hold an `<!--` or a `-->`: paragraphs, list forms, quotes, headings,
table forms, footnotes, definition lists, line blocks, fenced divs, raw HTML and LaTeX,
code, math, links, attributes and escapes. Decided by the owner on 2026-12-01: none of
these occurs in the measured chapters, so each waits for a document that needs it.

**Loud** (the audit reads a key pandoc does not render; an extra row to review):

- an email address (`someone.else@example.org` reads `example.org`), a URL containing
  `@key`, an escaped `\@key`, and `` `@key` `` in inline code;
- a key in a comment across lines that pandoc hides: a commented-out block, or a comment
  wrapped across lines of a paragraph.

**Silent** (the audit misses a citation pandoc renders):

- a braced key, `@{key}`, which the audit does not read;
- a key under 8 characters (`[@doe2021]`), dropped by `min_key_chars`, an argument a
  document with short keys lowers;
- an `<!--` pandoc does not read as opening a comment, closed by a `-->` later on the
  same line. Review found it in inline code (including raw inline code and a code span
  opened earlier), math, a link or image destination or title, an angle-bracket
  autolink, an attribute value (on a span, link, code or HTML tag), inline raw LaTeX
  (`\verb`, `\url{}`, any `\cmd{}`), a one-line `<script>`, a processing instruction
  `<?x ... ?>`, superscript and subscript, a footnote label, a grid, simple or multiline
  table's column boundary, and a mid-document YAML string. The mask reaches only to that `-->`.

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
