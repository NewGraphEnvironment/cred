# Code-check round 6 (#72, #73, #74): enumeration of the one-line comment rule

## Checklist read

- code-check.md, `## Mechanisms`: the prose of all fourteen H3s (A guard that fails toward pass; A fixture that cannot reach the failure mode; A proxy is not the property; Verification that reads its own output; A guard's scope, escape hatches, and remedies; A fix lands in one of two callers that share a harness; Restore the bug and prove the guard fires; A shared working tree...; A wrapper's exit is not the work; Zero-length, empty, and unset...; The probe is broken before the world is; Written data outlives the fix; Serialization loses meaning silently; One fact derived twice). Also "Documentation Staleness".
- code-check-r.md, from the index, for the tools this diff uses: "`strsplit()` drops a trailing empty field", "`\<` and `\>` are word boundaries in R's default regex", "`match()` treats NA as a matchable VALUE", "Under `R CMD check`, tests run from a temp dir against the INSTALLED package", "Tests that silently do not run", "`system2(stdout = TRUE)` warns on a non-zero exit instead of raising", "A `data-raw/` script must load the source tree, not the installed package". None of these turned up a finding.
- code-check-shell.md and code-check-spatial.md: nothing in their index touches this diff (no shell, no spatial code).

Method: a detached worktree of HEAD (ba72fbe), with `pkgload::load_all()`, and a harness that runs `.cit_keys_file()` and pandoc 3.9.0.2 (`markdown+autolink_bare_uris+tex_math_single_backslash --to json`, the `cite_oracle()` reader) on each case and sorts it into agree, loud, silent or mixed. The worktree is removed. `test-rmd.R` passes on HEAD (`NOT_CRAN=true`: 0 failed, 0 errors, 0 skipped, 187 expectations).

## Findings

- **[severity: bug]** R/rmd.R:278 (`.comment_spans()`, `c_at <- regexpr("-->", rest, fixed = TRUE)`): the rule "a comment closes at its first `-->`" is not pandoc's rule. pandoc refuses the whole comment, and prints the `<!--` as text, when `--!>` or `--` followed by spaces or tabs and then `>` comes before the first `-->`. `.comment_spans()` still masks up to the later `-->`, so a citation pandoc renders is dropped without a word. Measured:
  - `Text <!-- x --!> then [@aaaa2020Aaaa] -->`: pandoc gives `aaaa2020Aaaa`, the audit gives nothing.
  - The same happens with `-- >`, `--  >`, `--\t>` and `--- >` in place of `--!>`, and when a valid comment comes first on the line (`A <!-- a --> b <!-- c -- > d [@aaaa2020Aaaa] -->`).
  - `pandoc -t native` shows `Str "<!\8211"`, so pandoc read no comment at all.
  - Controls that agree: `-- !>`, `--a>`, `- - >`, and `-- [@k] > b -->` (pandoc hides the key in each); `--!>` with no later `-->` (both read the key).

  No test case and no Silent-list line covers this. research/citation-extraction.md:48 ("an `<!--` never closed, or escaped by an odd number of backslashes, is text") and the `.comment_spans()` header ("open and close (at the first `-->`)") both state the narrower rule. Unlike the contexts in the next finding, this one sits inside `.comment_spans()`'s own scan: the opener should count as text when `substr(rest, 1, c_at + 2)` matches `--!>|--[ \t]+>`, with the scan going on from `o + 4`. Before fixing, confirm the exact tokenizer rule against pandoc with a few more variants; mine were the ones listed here.
  - **Rule:** code-check.md "A proxy is not the property"

- **[severity: fragile]** research/citation-extraction.md, Silent list, third bullet ("in inline code, math, a link destination or an attribute value"), and the oracle test's `silent` vector (tests/testthat/test-rmd.R): the list of contexts where pandoc prints a one-line `<!-- ... -->` as text is incomplete. Each context below is silent, by measurement, and has no test case and no line in the Silent list. Under this round's rule each one is a defect:
  1. A link or image **title**: `[t](http://x.org "<!--") more [@k] -->`, with single quotes too, and `![a](x.png "<!--")`. The list names only the destination.
  2. An angle-bracket **autolink** holding `<!--`: `See <http://x.org/a<!--b> then [@k] -->`. The test's `autolink` case uses `<!-->`, which is an empty comment, so it agrees and cannot reach this.
  3. A **one-line `<script>`**, as a block or inline: `<script>var a='<!--';</script> [@k] -->`. (`<style>`, `<textarea>`, `<pre>`, `<code>` and `<span>` all agree.)
  4. **Inline raw LaTeX**: `\verb|<!--|`, `\url{http://x/<!--}`, `\texttt{<!--}`, `\textbf{a <!-- b}`, any `\cmd{<!--}`, and a one-line `\begin{x}...\end{x}`. This is the likeliest of the set in an R Markdown report built to PDF.
  5. **Column boundaries in grid, simple and multiline tables**: a cell `a <!--` beside a cell `[@k] -->` on one row line. Pipe tables agree, and so does a grid table too narrow to be one.
  6. **Superscript and subscript**: `^<!--^ then [@k] -->`, `~<!--~ ...`, `^a<!--b^`.
  7. An HTML **processing instruction**: `<?x <!-- ?> [@k] -->`.
  8. A **footnote label**: `Text[^<!--] then [@k] -->`.
  9. A **mid-document YAML block**, which `.yaml_strip()` does not blank, holding a list of strings: `x: ["<!--", "[@k] -->"]`.

  None of these occurs in the 106 measured chapters (774 against 774 after the change), so this is a gap in the record, not a regression found in real text. The fix is the record: either widen the Silent bullet to the general condition ("any construct in which pandoc does not read `<!--` as a comment: inline code and raw inline, math, raw TeX commands and environments, `<script>`, link destinations and titles, autolinks, attribute values, processing instructions, super/subscripts, footnote labels, and the column boundaries of grid, simple and multiline tables"), or list each one, and add a `silent` case for each so a change of direction shows. An inline HTML tag attribute (`<span title="<!--">`, `<iframe srcdoc="<!--">`), `[@k]{title="<!--"}`, display math and `\(...\)`/`\[...\]`, and inline code of any backtick count, `{=html}` or `{=latex}` raw inline included, I take as already recorded by "inline code", "math" and "an attribute value". They are silent and only the plainest form of each has a test case.
  - **Rule:** code-check.md "A guard's scope, escape hatches, and remedies" (terminate by enumeration; a literal set covers what the data holds today); code-check.md "A fixture that cannot reach the failure mode" (the `autolink` fixture)

- **[severity: fragile]** research/citation-extraction.md:25: "After #72, which hides a key inside a one-line **or block** comment: 774 and 774". The block-comment rule was removed in round 5 (ba72fbe). This sentence now describes a rule the code does not have, and the 774 count it cites was taken under the earlier rule. The note says elsewhere that the real commented citations are all one-line comments, so the number is probably unchanged. Say so, or re-run `data-raw/citation_compare-pandoc.R` and restate it.
  - **Rule:** code-check.md "Documentation Staleness"

- **[severity: fragile]** data-raw/citation_compare-pandoc.R:6: the header says the audit's keys have "HTML comments left out". Since round 5 only one-line comments are left out, and a key in a comment across lines is read. A reader of the script's output would expect a multi-line comment's key to show as a pandoc-only difference, when it shows as audit-only (loud).
  - **Rule:** code-check.md "Documentation Staleness"

## Enumeration

The verdict is the audit (`.cit_keys_file()`) against pandoc. Every case has `<!--` and `-->` on one line with a key between them unless it says otherwise. "Test" names the oracle case that covers the context, or "none". "Rec." means the research Silent or Loud list records it.

| Context | Probe | Verdict | Test | Rec. |
|---|---|---|---|---|
| inline code, 1 backtick | `` `<!--` then [@k] --> `` | silent | code_comment | yes |
| inline code, 2 and 3 backticks; a span opening before `<!--` | ``` ``<!--`` ```, ```` ```<!-- ``` ````, `` `x <!-- y` [@k] --> `` | silent | none | yes ("inline code") |
| key wholly inside inline code | `` `<!-- [@k] -->` `` | agree | none | n/a |
| raw inline `{=html}` / `{=latex}` | `` `<!--`{=html} [@k] --> `` | silent (in HTML output the raw `<!--` would itself hide the rest) | none | yes ("inline code") |
| inline math `$` | `$a <!-- b$ [@k] -->` | silent | math_comment | yes |
| `\(..\)`, `$$..$$` and `\[..\]` on one line | | silent | none | yes ("math") |
| link destination | `[t](http://x/<!--) [@k] -->` | silent | link_dest | yes |
| link destination in `<...>` | `[t](<http://x/<!-->) ...` | agree | none | n/a |
| image destination | `![a](x<!--.png) [@k] -->` | silent | none | yes ("link destination") |
| **link / image title** | `[t](u "<!--") [@k] -->` | **silent** | none | **no** |
| reference definition, destination | `[t]: http://x/<!--` (own line) | agree | none | n/a |
| reference definition with trailing text | `[t]: u "<!--" [@k] -->` | agree (both empty) | none | n/a |
| **angle autolink** | `<http://x.org/a<!--b> [@k] -->` | **silent** | autolink uses `<!-->` (agree) | **no** |
| email autolink | `<a<!--b@x.org> [@k] -->` | agree | none | n/a |
| bare URL | `http://x.org/a<!--b [@k] -->` | agree | none | n/a |
| span / link / code / image / cite attribute | `[t]{title="<!--"}`, `[t](u){title="<!--"}`, `` `x`{title="<!--"} ``, `[@b]{title="<!--"}` | silent | attr_value (span) | yes |
| header attribute | `# H {title="<!--"}` | agree (no `-->` can follow) | none | n/a |
| inline HTML tag attribute (quoted, single-quoted, unquoted, `<div ...>` opening a line, `<iframe srcdoc>`) | `<span title="<!--">x</span> [@k] -->` | silent | none | yes ("an attribute value") |
| unclosed tag swallowing the opener | `<b <!-- [@k] --> after` | agree | none | n/a |
| **one-line `<script>`** | `<script>var a='<!--';</script> [@k] -->` | **silent** | none (block_script is multi-line) | **no** |
| `<style>`, `<textarea>`, `<pre>`, `<code>`, `<span>` content | `<style>a{content:'<!--'}</style> [@k] -->` | agree | none | n/a |
| **processing instruction** | `<?x <!-- ?> [@k] -->` | **silent** | none | **no** |
| `<? ` with a space, CDATA, `<!DOCTYPE` | | agree | none | n/a |
| **inline raw LaTeX** | `\verb\|<!--\|`, `\url{..<!--}`, `\texttt{<!--}`, `\textbf{a <!-- b}`, `\foo{<!--}`, one-line `\begin{x}..\end{x}` | **silent** | none | **no** |
| line inside indented code / `~~~` / ```` ```{=html} ```` / `verbatim` | | agree (key not rendered either way) | tilde/indent cases (multi-line) | n/a |
| raw HTML block on one line | `<div><!-- [@k] --></div>` | agree | none | n/a |
| pipe table, comment across `\|` (header, body, three columns) | `\| a <!-- \| [@k] --> \|` | agree | pipe_cell | n/a |
| **grid table cell boundary** | `\| a <!--    \| [@k] -->       \|` in a valid grid | **silent** | none (grid_cell is multi-line) | **no** |
| **simple / multiline table column boundary** | `  x <!--   [@k] -->` under dashed columns | **silent** | none | **no** |
| table caption with inline code | `: Cap `` `<!--` `` [@k] -->` | silent | none | yes ("inline code") |
| heading, definition term, pipe cell with inline code | | silent | none | yes ("inline code") |
| entities | `&lt;!--`, `<!&#45;-` | agree | none | n/a |
| escapes | `\<!--`, `\\<!--`, `\\\<!--`, `<\!--`, `<!\--` | agree | escaped_one/two/three | n/a |
| **tokenizer early close** | `<!-- x --!> [@k] -->`, `-- >`, `--\t>`, `--- >` | **silent** | none | **no** (Finding 1) |
| `-- !>`, `--a>`, `- - >`, `<!---->`, `<!-- x --->`, `<!--!>` | | agree | none | n/a |
| **superscript / subscript** | `^<!--^ [@k] -->`, `~<!--~`, `^a<!--b^` | **silent** | none | **no** |
| strikeout | `~~a <!-- b~~ [@k] -->` | agree | none | n/a |
| bracketed span text, link text, citation suffix | `[a <!-- ]{.c} [@k] -->` | agree | link_text, in_bracket | n/a |
| **footnote label** | `Text[^<!--] [@k] -->` | **silent** | none | **no** |
| line block, heading, `$5 ... $6` prose | | agree | line_block (multi-line) | n/a |
| **mid-document YAML, list of strings** | `x: ["<!--", "[@k] -->"]` | **silent** | none | **no** |
| mid-document YAML, separate keys | | agree | none | n/a |

`.comment_spans()` mechanics, each probed:

- **The per-line scan.** Only lines holding `<!--` are scanned. A line holding only `-->` adds no span (`close_first` agrees).
- **`from` past an escaped opener** goes to `o + 4`. For `<!-->` it goes to `o + 5`, and for `<!--->` to `o + 6`. `<!---->` reaches neither empty branch, because `rest` is `"-->"` and does not start with `->`, so it closes as a normal comment; this agrees with pandoc.
- **An unclosed opener** breaks out of the line. That is right, because any later opener on the line is also unclosed.
- **Several comments on one line** each give their own span (`two_inline`, `emoji`). A nested `<!--` closes at the first `-->` (`nested`).
- **Position arithmetic.** For `end <- o + 4 + c_at + 1`: the `-->` starts at column `o + 3 + c_at`, so its `>` is at `o + 5 + c_at`, which matches. `line_start[l] + c(o, end) - 1` uses the same base as `.in_comment()`'s `line_start[line] + col - 1`.
- **Non-ASCII.** Precomposed é, a combining accent and astral emoji all agree, because `nchar()`, fixed `regexpr()` on UTF-8 and stringr all count code points.
- **Leading whitespace.** A tab, a `  >  ` quote marker, a quote marker followed by a non-breaking space, and a lazy quote line all map correctly through `lead`.
- **CRLF.** `readLines()` strips the `\r`, and the masks land.
- **A line ending in `<!--`.** `rest` is `""`, so the scan breaks and the line is read, which is correct.
- **`o == 1`.** `substr(x, 1, 0)` is `""`, so `slashes` is 0.

The only bug the scan has is Finding 1.

## Prose claims

- **R/rmd.R roxygen (`crd_cit_ext_rmd`)**, "A key inside an HTML comment that opens and closes on one line (`<!-- ... -->`) is not read, because pandoc renders nothing there": holds for a comment pandoc reads as one. The "because" overclaims for the recorded and unrecorded silent contexts, and for Finding 1, where pandoc renders the key and the audit still drops it.
  - "A key in a comment over several lines is read: whether pandoc hides it depends on the block": holds, apart from a one-line comment nested inside it, which pandoc hides too.
  - "The comment's text stays in the paragraph, so the paraphrase ... is the sentence as written": holds (tests).
- **R/rmd.R:188 (`.cit_read` comment)**, "the spans of its HTML comments": overclaims. They are the one-line comments only.
- **R/rmd.R:218 (`.para_keys` comment)**, "A key inside a one-line HTML comment is left out, because pandoc renders nothing there": the same nuance as the roxygen.
- **R/rmd.R:245 (`.comment_spans` header)**:
  - "the HTML comments the audit is sure pandoc hides: those that open and close (at the first `-->`) on one line": overclaims. Finding 1 and the silent contexts show the audit is not sure.
  - "research/citation-extraction.md lists where this differs from pandoc": overclaims. The list is incomplete (Finding 2).
  - The parenthesis on blocks and the escape and empty-comment rules: hold.
- **NEWS.md top**, "no longer reads a citation inside an HTML comment that opens and closes on one line ..., which pandoc does not render; a comment over several lines is still read": holds, with the same "pandoc does not render" nuance.
  - "Measured on 106 real chapter files, that was the only place ... differed; a few rarer forms still differ ..., none of them found in those chapters": holds. The post-change run gives 774 against 774.
  - The `crd_aud_upd()` advice: plausible. I did not probe it beyond the test-audit case.
- **README.Rmd / README.md**: "A citation inside an HTML comment that opens and closes on one line ... is not audited, because pandoc does not render it" has the same nuance. "one in a comment spread over several lines is still read" holds. "Measured on real reports, the audit reads the citation keys pandoc renders, apart from a few rare forms" holds.
- **vignettes/citation-audit.Rmd**: has the same sentence and the same nuance. "(one in a comment over several lines is still read)" holds.
- **CLAUDE.md:239**:
  - "differed only inside HTML comments" holds.
  - "masks a key only inside a comment that opens and closes on one line (... an odd run of backslashes escapes the `<!--`)" holds, apart from Finding 1.
  - "The forms that still differ from pandoc are tabled in the research note; the oracle test asserts each still does" overclaims (Finding 2: at least nine contexts are not tabled or asserted).
- **CLAUDE.md:37-39 (architecture)**, "one-line HTML comments masked": holds.
- **research/citation-extraction.md**:
  - Line 25, "one-line or block comment": stale (Finding 3).
  - "HTML comments", "a comment runs from `<!--` to the first `-->`" and line 48's list of what is text: incomplete (Finding 1).
  - "The audit ... hides a key only in a comment that opens and closes on one line, and reads a key in a comment across lines": holds.
  - "Where the audit is unsure it errs loud": overclaims (Finding 2: it errs silent in the listed contexts).
  - Line 62, "so a `<!--` inside an R string opens nothing": overclaims. It holds for a chunk fenced at column 0, which `crd_chnk_strip()` blanks, but not for inline R code (`` `r '<!--'` [@k] --> `` is silent, recorded only as "inline code") or for a chunk indented in a list item, which is not blanked.
  - "Masked, not deleted" and "leaves an older audit at its next update": hold.
  - Silent list: incomplete (Finding 2).
- **data-raw/citation_compare-pandoc.R:6**, "HTML comments left out": stale (Finding 4).
- **tests/testthat/test-rmd.R comments**:
  - "pandoc renders nothing inside `<!-- ... -->`": holds for a real comment.
  - "a comment across lines is read, whatever its block" holds.
  - The oracle header, "Every case is one of three ... A change on either side moves a case between lists": holds for the cases it holds.
  - "The comment cases probe each construct review found able to hold an `<!--` or a `-->`": holds as history, but the set is not complete (Finding 2).
  - The test title "a comment cannot leave the list item it opens in" describes pandoc. Its expectation, all four keys, agrees with pandoc, so it holds.
- **tests/testthat/test-audit.R**, "The comment's key is masked, not its text deleted": holds.

index, diff and changed files read from file
