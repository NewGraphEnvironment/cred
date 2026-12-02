# Code-check round 3 — branch 77 against origin/main (d2d29d6)

## Checklist read

- code-check.md: every H3 under `## Mechanisms` read as prose (the 14), table rows skipped. Under "Rules that stand alone" I read "An assertion that matches an interpolated value cannot see the claim around it". 24 headings not read.
- code-check-r.md: read "`\<` and `\>` are word boundaries in R's default regex, not escaped `<` and `>`", "Tests that silently do not run", "Under `R CMD check`, tests run from a temp dir against the INSTALLED package", "`system2(stdout = TRUE)` warns on a non-zero exit instead of raising, so a `tryCatch(error =)` around it never fires", "`strsplit()` drops a trailing empty field, so a trailing separator vanishes", "A `data-raw/` script must load the source tree, not the installed package", "`paste()` with a zero-length argument returns length ONE, not zero", "Cross-function consistency for label/string normalization". 128 not read.
- code-check-shell.md: none apply (no shell in the diff). 76 not read.
- code-check-spatial.md: none apply. 99 not read.

## The mechanism behind rounds 1 and 2

The audit reads the document as one flat character stream. pandoc reads it as a tree. Round 1 (the Quarto type's case) and round 2 (an escaped `<!--`, and `<!--` in a `~~~` or indented code block) are both the same assumption: a regex over the raw text gives pandoc's answer whatever the context around the match. For HTML comments, `.comment_spans()` (R/rmd.R:251-256) runs one `<!--.*?-->` regex over every line joined by `"\n"`. That assumes pandoc reads `<!--` ... `-->` the same way at every point in the document. It does not, for two reasons:

1. **pandoc parses each container's content as its own sub-document.** That covers a list item, a blockquote, a table cell and a footnote definition. A comment opened inside a container cannot close outside it, so pandoc prints it as text, as an unclosed `<!--` (the doc's own rule).
2. **Some contexts are literal text, and inside them `<!--` is not markup.** That covers code (recorded), inline and display math, and autolinks.

On top of both, pandoc's comment grammar is not exactly "to the first `-->`".

Every place this reaches, probed with pandoc 3.9.0.2 reading `markdown+autolink_bare_uris+tex_math_single_backslash`, the same oracle the tests and the data-raw script use. Each probe compared `.cit_keys_file()` from a worktree of HEAD with pandoc's `Cite` ids:

| context of the `<!--` | audit | pandoc | status |
|---|---|---|---|
| plain paragraph, across lines and blank lines | masks | masks | handled |
| top-level block comment between list items, blank-line separated | masks | masks | handled |
| heading line, link text | masks | masks | agrees |
| blockquote whose comment closes in the quote, or lazily after it | masks | masks | agrees |
| backslash-escaped `\<!--` | text | text | handled (round 2) |
| ```` ``` ```` chunk, YAML front matter | blanked | n/a | handled |
| inline code, `~~~` block, indented code block | masks | text | recorded known difference |
| **list items commented out with no blank line before `<!--`** | masks | text | **defect** |
| **comment opened in a list item, closed in a later item** | masks | text | **defect** |
| **comment opened in a blockquote, closed after a blank line outside it** | masks | text | **defect** |
| **comment opened in a pipe-table cell, closed after the table** | masks | text | **defect** |
| **comment opened in a footnote definition, closed after it** | masks | text | **defect** |
| **`<!--` inside inline `$...$` or display `$$...$$` math** | masks | text | **defect** (not recorded: math is not code) |
| **`<!--` inside an autolink `<http://...>`** | masks | text | **defect** (not recorded) |
| **`<!-->`, `<!--->`, a comment containing `--!>`** | masks to the next `-->` | empty comment or text, rest rendered | **defect** (rare) |

## Findings

- **[severity: bug]** R/rmd.R:251-256 (`.comment_spans()`), used by `.in_comment()` at R/rmd.R:261. A `<!--` inside a pandoc container (list item, blockquote, table cell, footnote) whose `-->` lies outside that container opens a mask in the audit that runs to the `-->`. pandoc prints that `<!--` as text and renders every citation in between. The realistic instance is commenting out list items by wrapping them in a comment with no blank line before it. Both shapes below are measured:

  ```
  - item a [@keyAAAAAAAA].
  <!-- - item b [@keyBBBBBBBB].
  - item c [@keyCCCCCCCC]. -->
  - item d [@keyDDDDDDDD].
  ```

  The same holds with `<!--` and `-->` each on a line of their own. In both, the audit reads A and D, while pandoc renders A, B, C and D (the HTML shows items b and c as list items, with a stray `<!–` and `–>`). It also happens for `- item a [@A]. <!-- unsure` followed by `- item b [@B]. -->`. In each case cited claims the reader sees get no audit row, silently. On an existing audit, `crd_aud_upd()` then drops those citations' rows, human reviews included, by the rule for a citation no longer in the text, though they are still cited. This is the failure round 2 called a bug (a rendered citation dropped up to the next `-->`), reached through block structure rather than escaping or code. It is not one of the recorded known differences: the recorded row is "`<!--` in code the audit does not blank", and none of these is code. The roxygen at R/rmd.R:47-49 (and man/crd_cit_ext_rmd.Rd:38), the comment at R/rmd.R:244-246 and research/citation-extraction.md:39 all state "As pandoc reads it, a comment runs from `<!--` to the first `-->` after it, across lines and blank lines". That is true only for a comment that opens and closes in the same container, so the documented rule is the compression that dropped the condition. All the oracle's `agree` comment fixtures (tests/testthat/test-rmd.R:550-555) sit in top-level paragraphs. That shared property is what this defect depends on, so the oracle cannot reach it. The literal-context instances (math, autolinks) and the comment-grammar edges (`<!-->`, `<!--->`, `--!>`) are the same mechanism. Each is rare, and none is recorded.
  - **Rule:** code-check.md "A proxy is not the property" ; code-check.md "A fixture that cannot reach the failure mode" ; code-check.md "A guard's scope, escape hatches, and remedies"

## Other checks, no finding

- `.in_comment()`'s position mapping (`lead`, `offset`, `line_start`): correct for leading whitespace, `>`-stripped quote lines, and multibyte text (accented letters, em dash, curly quotes, a check mark), probed under both a UTF-8 locale and `LC_ALL=C`.
- Quarto skip: compared case-insensitively after trailing punctuation is cut. `@eqbal2021-...` and `@sec2019...` are kept. `.chapter_ext` accepts any case of `qmd` and keeps `.Rmd` exact, as before.
- R/store.R roxygen sentence: `crd_store_push()` exists and records the manifest; accurate.
- Public text: no added line names a host, local path, client or report. The planning files' bare name for the private conventions repo is the accepted exception.

index, diff and changed files read from file
