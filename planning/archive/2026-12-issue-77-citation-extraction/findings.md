# Findings — Backlog move 7: citation extraction and store connect doc (#77)

## Issue context

**If we do it:** the audit finds exactly the citations pandoc renders, measured on real chapters, Quarto documents audit correctly, and `?crd_store_connect` stops saying pushing is out of scope. **If we never do:** the regex's disagreements with pandoc stay unmeasured, Quarto cross-references keep producing false rows, and the help page keeps misleading.

Planned from `planning/backlog.md`; waits on move 6, whose PR also edits `R/audit.R` and `vignettes/citation-audit.Rmd`. Run `/planning-init <this issue>`: one phase per batch, one PR. If the plan finds a batch, or one of its members, is more than one PR's work, it carries the first piece and files each other piece as its own issue naming move 7.

## Batch 13: Citation extraction

Why here: one measurement on real chapters is the oracle for both, and both change which keys `.cit_ext_rmd()` and `.sent_cites()` read. Touches: `R/rmd.R`, `R/sentence.R`, `R/audit.R`, `tests/testthat/test-rmd.R`, `tests/testthat/test-sentence.R`, `README.Rmd`, `vignettes/citation-audit.Rmd`, a new `research/citation-extraction.md`. Gate: pandoc's AST or a narrower regex, decided from #72's diff; which Quarto cross-reference prefixes are skipped. A change here changes the rows a downstream report's audit holds.

| issue | title |
|---|---|
| #72 | Measure the audit's citation regex against pandoc's citation parser |
| #73 | Audit Quarto documents: cross-references read as citation keys, chapter order |

## Batch 14: Store connect doc

Why here: a one-sentence roxygen fix riding with batch 13's PR. Touches: `R/store.R`, `man/crd_store_connect.Rd`. Gate: none.

| issue | title |
|---|---|
| #74 | ?crd_store_connect says pushing a store is out of scope, but crd_store_push() exists |

### Member #72: Measure the audit's citation regex against pandoc's citation parser

#### Problem

The audit finds citations in a document with a regular expression, `@([A-Za-z][A-Za-z0-9_:./-]+)` in `.cit_ext_rmd()` (`R/rmd.R`), with trailing punctuation stripped and keys under 8 characters dropped. Pandoc, which renders the document, has its own citation parser, and whatever pandoc reads as a citation is what the reader sees cited. Where the two disagree, the audit either misses a claim's citation or audits one that does not exist. Whether they disagree on real documents has not been measured.

#### Findings

Cases the regex may get wrong, each unconfirmed:

- an email address or an `@` handle in prose, read as a key;
- a key shorter than 8 characters, dropped by the length guard;
- forms pandoc reads specially: suppress-author `[-@key]`, locators (`[@key, p. 4]`, `[@key, ch. 2]`), prefixes and suffixes inside brackets, and keys in curly braces (`@{key}`);
- a citation inside inline code, or in text pandoc does not treat as prose;
- a key ending in `.`, `:` or `/`, where stripping trailing punctuation could cut a real key short.

`pandoc --to json` returns every `Cite` element with its keys, exactly as pandoc reads them, so it is an independent reference to measure the regex against.

#### Tasks

- [ ] Run both extractors over the chapter files of two real reports: per file, the keys the regex finds and pandoc's `Cite` keys (from `pandoc --to json`, after knitr's code chunks are stripped as the audit strips them).
- [ ] Diff them: keys the regex misses, keys it invents, and keys it reads in a different form. Name each by its pattern, not its report.
- [ ] Decide from the diff. If the two agree, keep the regex and record the result. If they differ, weigh switching extraction to pandoc's AST (an external binary the audit does not need today; R Markdown users have it through RStudio or the `pandoc` package) against narrowing the regex, and bring that choice to a plan.
- [ ] Record the measurement in `research/` (`research/citation-extraction.md`), with the reports described in aggregate.

#### Context

Raised in discussion while reviewing #65's PR: is the `@citekey` route brittle? Finding the citation is one of the three links cred depends on (citation in the draft → Zotero item → file), and the only one not yet measured. The other two fail loudly: an unresolved or repeated key is left unresolved with a warning, never guessed. Other citation forms (Word field codes, LaTeX `\cite{}`) and DOIs as a fallback way to identify a source are not part of this issue; they wait for a real need.

### Member #73: Audit Quarto documents: cross-references read as citation keys, chapter order

#### Problem

`crd_aud_write(pattern = "[.]qmd$")` reads Quarto chapters, but two things go wrong, measured on two toy `.qmd` chapters while planning #61 (#71's Quarto check):

- **Cross-references become citation rows.** Quarto writes a cross-reference as `@<type>-<label>` (`@sec-habitat`, `@fig-temp`, `@tbl-x`, `@eq-x`), which the key matcher reads as a pandoc citation. `See @sec-habitat.` produced a row with `citation_key = "sec-habitat"`, and `As @fig-temp shows, ... [@doe2021NoFile]` put `fig-temp` into the real citations' claim group. Bookdown's `\@ref(fig:x)` does not collide.
- **Chapter order assumes `.Rmd`.** `.chapter_order()` (`R/audit.R`) takes the number from `^([0-9]+)-.*\.Rmd$`, so a `.qmd` gives `NA` with a coercion warning and chapters sort out of order.

A callout div's sentence, `#|` chunk options and a caption inside a chunk were all handled.

#### Tasks

- [ ] Skip Quarto's cross-reference prefixes (`sec-`, `fig-`, `tbl-`, `eq-`, `lst-`, `thm-` and the other reserved ones) in the key matcher, or only when reading `.qmd`; check against a citation key that genuinely starts that way
- [ ] Order chapters by the leading number whatever the extension
- [ ] Then document Quarto as supported (the README and the vignette leave it out until this lands)

### Member #74: ?crd_store_connect says pushing a store is out of scope, but crd_store_push() exists

#### Problem

`?crd_store_connect` (`R/store.R`, its description) still says pushing a store is out of scope for this package. `crd_store_push()` has shipped since v0.3.0 (#24), so the sentence sends a reader looking for a tool outside cred.

Noticed while reviewing the plan for #61.

#### Task

- [ ] Replace the sentence with a pointer to `crd_store_push()`, and grep the package docs and vignettes for other copies of it

## Plan-mode probe (2026-12-01)

Scratchpad probe, to be committed as `data-raw/citation_compare-pandoc.R`. Regex
(chunks and YAML stripped, trailing punctuation cut, keys >= 8 chars) against pandoc
3.9.0.2 `Cite` elements (`--from markdown+autolink_bare_uris+tex_math_single_backslash
--to json` on the chunk-stripped file), per file, as key multisets.

- 5 real bookdown reports, 106 chapter files: regex 483 keys, pandoc 479. All 4
  differences are citations inside `<!-- ... -->` (2 keys in 2 files), read only by the regex.
- First two reports alone (295 keys): exact agreement.
- Synthetic disagreements: email, URL, `\@` escape, plain inline code, `@{braced}` key
  (incl. `@{smith.2020:x/y.}`), key under 8 chars. Each occurs 0 times in the 106 chapters.
- Synthetic agreements: `[-@key]`, locators `p. 4` / `ch. 2`, prefix/suffix, internal `.`,
  trailing `:` stripped, `@handle` (pandoc cites it too), `\@ref()` (neither).
- Quarto `@sec-x` / `[@fig-x]` are `Cite` elements to pandoc too: the skip is Quarto's rule.

## Comment edge cases, pandoc 3.9.0.2 (2026-12-02)

A comment runs from `<!--` to the first `-->`, across lines and blank lines (`block_span_blank`,
`inline_span_lines`, `inline_span_blank` all hide the key). An unclosed `<!--`, block or inline,
is text: its keys render. A `-->` before `<!--` is text. Two comments on a line each hide only
their own keys. `--` inside a comment does not close it. An indented (3-space) comment block
hides. `<!--` inside inline code is not a comment.

## Mechanism notes

- `.cit_read()` / `.para_keys()` / `.cit_keys_file()` split out of `.cit_ext_rmd()` so the
  extractor, the data-raw comparison and the oracle test read keys through one function.
- `.rmd_paragraphs()` gained `lead` (characters trimmed from each line's start, `>` included),
  so a paragraph position maps back to its raw line column for the comment mask.
- `line_multi()` uses `.sent_cites()` on the raw line, so a line holding a rendered and a
  commented citation of one key reads "multi" and adds that line's text to `wider_paraphrase`.
  That text is matched only exactly, against an old row, so it moves no review.
- Mutation check: removing `!.in_comment()` turns 10 expectations red (test-rmd.R 426-558).
- After the change, the comparison over the five reports: 774 keys each, 0 disagreements
  (778 regex keys before, the 4 commented ones being the whole difference).

## Errors Encountered

| Error | Resolution |
|-------|------------|
| `data-raw` script run from another directory: `pkgload_no_desc` | Run from the package root, as its header says |
