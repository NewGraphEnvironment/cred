# Plan review for #77 (Plan agent, 2026-12-02, run beside Phase 1)

Each finding with its verdict after a probe.

## Blocker

- **An unclosed `<!--` must mask nothing; a stray `-->` is ignored; the first `-->` closes.**
  Agreed. pandoc measured (`findings.md`, "Comment edge cases"): unclosed is text. The mask is
  `(?s)<!--.*?-->` on the joined lines, so an unclosed `<!--` matches nothing. Tests:
  "only a closed comment hides a key, and a close before an open hides nothing".

## Gap

- **Where the mask is measured.** Already handled: `.rmd_paragraphs()` returns `lead`, the
  characters trimmed (and the `>` marker) from each line's start, so a paragraph position maps
  to its raw line column. Tests cover an indented wrapped comment and a blockquote.
- **Comment crossing a blank line; indented line; `<!--` in inline code.** The first two are
  tested. The inline-code case is a known difference, recorded in research and asserted in the
  oracle test's known set (owner's 2026-12-01 decision: build when a document needs it).
- **Mask after the strips.** Already so: `.cit_read()` strips chunks and YAML, then finds
  comments. Tested ("a comment inside a code chunk is already blanked").
- **No test proves the reason for masking.** Taken: `test-audit.R`, "crd_aud_upd keeps the
  review of a rendered key beside a commented one (#72)".
- **Hook docs for `.qmd`; compare the extension in lower case.** Taken into Phase 2 and Phase 4.

## Assumption

- **A reviewed commented row can be fuzzy-matched to an edited sentence.** Accepted: the
  update's existing rule for any citation leaving the text. NEWS says to run the update before
  other edits.
- **`.sent_cites()` unchanged is required.** Agreed; no change.
- **`.section_name()` for `.qmd` changes the join key.** Accepted (Quarto was unsupported, and a
  `.qmd` section was the whole file name). NEWS says an existing `.qmd` audit's reviews will not
  join.
- **Keep the new regex to `.Rmd`/`.qmd`.** Taken: `\\.(Rmd|qmd)$`, case-insensitive for qmd only
  where the Quarto skip is decided; `.section_name()` keeps lower-case `.rmd` as it was.

## Scope

- **Unnumbered Quarto books (`_quarto.yml` order) and `crossref: custom` types are not covered.**
  Accepted as out of scope; documented in the README/vignette and research.

## Acceptance

- **The probe must call the package's extractor.** Already so: `data-raw/citation_compare-pandoc.R`
  compares `.cit_keys_file()` (every key occurrence before the per-sentence collapse) with pandoc.
  Local only (private reports); said in research.
- **"Finds exactly what pandoc renders" overclaims.** Taken: research and NEWS say "the citations
  pandoc renders, apart from seven recorded forms".
- **Oracle test depends on pandoc's version.** Taken: `skip_on_cran()`, reader extensions pinned,
  comment cases in the agree set.

## Ordering

- **Quarto prefix list depends on the installed Quarto.** Taken: hard-code the list with its
  source version, no test reads Quarto.
