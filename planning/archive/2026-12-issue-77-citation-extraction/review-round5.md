# Code-check round 5 (#72, #73; branch 77-backlog-move-7, reviewed at 4905ad6 against origin/main d2d29d6)

## Checklist read

- code-check.md, `## Mechanisms`: the prose of every H3 (A guard that fails toward pass; A fixture that cannot reach the failure mode; A proxy is not the property; Verification that reads its own output; A guard's scope, escape hatches, and remedies; A fix lands in one of two callers that share a harness; Restore the bug and prove the guard fires; A shared working tree...; A wrapper's exit is not the work; Zero-length, empty, and unset are three different things; The probe is broken before the world is; Written data outlives the fix; Serialization loses meaning silently; One fact derived twice), and Documentation Staleness.
- code-check-r.md: Moving prose into a code chunk hides it from tools that scan the document; Tests that silently do not run; Under `R CMD check`, tests run from a temp dir against the INSTALLED package; `nzchar(NA)` is TRUE; `system2(stdout = TRUE)` warns on a non-zero exit instead of raising; A `pkg::` call in a test passes `devtools::test()` and fails `R CMD check` if `pkg` is undeclared (jsonlite and stringr are in Imports).
- code-check-shell.md and code-check-spatial.md: index only. No shell or spatial code in this diff.

Method: a detached worktree of HEAD (since removed), `pkgload::load_all()`, and the test's own `cite_oracle()` against `.cit_keys_file()` (pandoc 3.9.0.2), over about 65 new cases. Each case below names the verdict it got.

## Findings

- **[severity: bug]** R/rmd.R:278 — Rule (b) masks rendered citations over several lines when the `<!--` sits inside a block that pandoc reads verbatim across blank lines. Rule (b) treats every unindented `<!--` after a blank line as the start of an HTML block. Inside a construct whose content pandoc takes verbatim, blank lines included, it is not a block start. The audit then masks from there to the next `-->` anywhere later in the file. That can be the close of any later, unrelated comment, or a `-->` arrow in prose, and every rendered citation in between is silently dropped. Each case below has the shape `<opener>\ncontent\n\n<!-- x\n<closer>\n\nShown [@aaaa2020Aaaa]\n\nz -->`. pandoc reads `[@aaaa2020Aaaa]` in every one and the audit reads nothing (SILENT):
  - a `~~~` fenced code block (`tilde_block`), and a `~~~~` fence holding `~~~` (`tilde_long`). `crd_chnk_strip()` blanks only backtick fences, so this code reaches `.comment_spans()`;
  - a raw `<script>` block (`script_block`);
  - raw LaTeX environments: `\begin{verbatim}`, `\begin{tabular}`, `\begin{equation}`, `\begin{itemize}` (`latex_block`, `latex_tab`, `latex_env_eq`, `latex_raw_begin_after`);
  - a multiline table, whose rows are separated by blank lines, with a cell starting at column 0 with `<!--` (`multiline_table`, `multiline_tbl_row`);
  - lines that `crd_chnk_strip()` blanks but pandoc does not take as a fence. Example: a ```` ```` ```` fence holding ```` ``` ```` lines (`fourtick`): the inner fence toggles the stripper off, so a `<!--` after it is exposed with a "blank" line before it. Another: inside a list item, two lazy lines that open with inline triple-backtick code (`inline_tick_lines`; pandoc reads both keys and the audit reads none).

  The existing `agree` cases `tilde_comment`, `script` and `latex_env` place the `<!--` mid-line, so they exercise only rule (a) and the "unsure" branch, never rule (b). That is why the oracle does not see this. A real Rmd chunk between a list item and the comment is not affected: knitr leaves a blank line for an `include=FALSE` chunk and a fenced block for an echoed one. I checked this by knitting such a file, and pandoc on the knitted .md agrees with the audit. Possible fixes, for the owner to choose: blank `~~~` fences (and longer backtick fences, counted) before the comment scan, and refuse rule (b) while a raw `<script>`/`\begin{` block or a multiline table is open. Or record these as `silent` cases in the oracle and in the research note's Silent list. The first sentence of the `.comment_spans()` comment ("hides keys only where every block agrees") is false until one of the two is done.
  - **Rule:** code-check.md "A fixture that cannot reach the failure mode" (the verbatim-container fixtures never put `<!--` in the one position rule (b) acts on), and "A guard's scope, escape hatches, and remedies" (terminate by enumeration; the class recurred one axis over)

- **[severity: bug]** R/rmd.R:276 — An abrupt-close comment `<!-->` or `<!--->` that opens a block hides the lines after it. pandoc closes such a comment at once. `closes[closes >= o + 4L]` skips the `-->` that overlaps the opener, so the audit pairs it with the next `-->`. With rule (b) that runs over lines: `"<!-->\ntext [@aaaa2020Aaaa]\n-->"` and `"<!--->\ntext [@aaaa2020Aaaa]\n-->"` give pandoc `aaaa2020Aaaa` and the audit nothing (SILENT, `block_abrupt`, `block_abrupt3`). This is not the recorded same-line `early_close` form: it is a multi-line mask. The same-line `<!--->` (`"Empty <!---> then [@aaaa2020Aaaa] and -->."`, SILENT) is also absent from the test and from the research note's list of exotic forms, which names only `<!-->`. Fix: when the text right after `<!--` is `>` or `->`, record an empty comment (no mask) and move on. That also turns the recorded `early_close` case into agree. `<!---->` already agrees (`four_dash`, `block_four`).
  - **Rule:** code-check.md "A proxy is not the property" (the 4-character offset stands in for "the close pandoc accepts")

## Enumeration check

Mechanism: where `.comment_spans()` masks, the mask must be a subset of what pandoc hides. It masks only under (a) open and close on one line, or (b) an unindented `<!--` after a blank line (or on line 1), running to the first `-->`.

**Rule (b): every block context I probed.** Each case below has the `<!--` unindented after a blank line, with the close on a later line:

| context | verdict |
|---|---|
| between list items (`list_between`) | agree |
| after a list item's continuation (`list_cont_after`) | agree |
| fenced div, comment inside (`fenced_div`, `fenced_div_in`) | agree |
| straight after a `:::` fence, no blank (`after_fence_div`) | loud |
| after a heading (`after_heading`) | agree |
| after a pipe table (`after_table`) | agree |
| after a grid table (`grid_blank`) | agree |
| after a footnote, then its continuation (`fn_after`) | agree |
| after a definition (`deflist_after`) | agree |
| after a blockquote (`quote_after`) | agree |
| after a line block (`lineblock_after`) | agree |
| after an HTML block (`html_after`) | agree |
| after a line ending in two spaces (`two_space`) | agree |
| after a line ending in a backslash (`backslash`) | agree |
| after indented code (`indent_code_after`) | agree |
| after a mid-document YAML block (`yaml_mid`) | agree |
| after front matter, no blank (`yaml_first`) | agree |
| after an example list `(@)` (`example_list`) | agree |
| after a bookdown text reference (`ref_text`) | agree |
| a whitespace-only or tab-only "blank" line (`ws_blank`, `tab_blank`) | agree |
| CRLF line ends (`crlf_like`) | agree |
| leading BOM (`bom`) | agree |
| `====` setext line inside the comment (`setext_under`) | agree |
| inside `<div>`, `<details>`, `<svg>`, `<table>` (`div_html`, `details`, `svg`, `table_html`) | agree |
| inside `<pre>`, `<style>`, `<textarea>` | agree |
| inside display `$$` math (`display_math`) | agree |
| inside a backtick-fenced raw block, which the stripper blanks (`tick_info`) | agree |
| text after `-->` on the close line (`after_swallow`) | agree |
| comment on line 1, closed on line 2 (`first_line`) | agree |
| block comment followed by another (`block_then_close_same`) | loud |
| escaped `\<!--` at line start (`escaped_block`) | agree |

A lazy continuation can never follow a blank line, so it cannot reach rule (b). A chunk-blanked line before `<!--` in a real knitted document gives a real blank or a fence boundary, as described under the first finding.

**Rule (b) misses (DEFECTS, first finding).** The `<!--` sits inside `~~~` code, a long backtick fence holding ```` ``` ```` lines, raw `<script>`, a raw LaTeX environment or a multiline table, or follows lines the stripper misreads as fences. Also an abrupt `<!-->`/`<!--->` opening a block (second finding).

**Rule (a), same line.** The only silent forms are an `<!--` that pandoc does not take as a comment open:

- the recorded inline code, math, autolink, link destination, attribute value and `<!-->`;
- unrecorded: `<!--->` (second finding);
- inline code that opens on an earlier line, ``"Text `x\n<!--` [@aaaa2020Aaaa] -->"`` (SILENT). This is the recorded inline-code form wrapped, and the research note's wording ("in inline code ... closed later on the same line") covers it.

`<!--- --->`, `<!---->` and `--` inside a comment all agree.

**Constructs absent from the oracle test, besides the defects above.** Everything in the rule (b) table above is absent. All of it agrees or is loud, so none is a defect. If the test is to be the enumeration it claims to be, I suggest adding at least: `tilde_block`, `script_block`, `latex_tab`, `multiline_table`, `fourtick`, `block_abrupt`, `abrupt3`, and one of the list or footnote rule (b) cases.

**`.comment_spans()` code review (item 2).**

- Escape count: `before` is the line's text up to `<!--`, and the run of trailing backslashes is counted; an empty `before` gives 0. Correct, including `\<!--` at column 1, where `before` is `"\"`.
- Rescan after an accepted span: correct. Opens inside an accepted span are skipped. Rejected opens do not advance `after`, so a later same-line or block comment inside a rejected one is still judged. Checked with `rescan_after` and `html_comment_in_comment` (agree), and earlier rounds' `nested`.
- `findInterval` at line ends: neither `<!--` nor `-->` can start on a `\n`, so neither lands on a boundary.
- Empty lines vector: returns early. Through `.cit_read()` an empty file gives `line_start = 1` and zero paragraphs; I ran `crd_cit_ext_rmd()` on an empty file and got a 0-row tibble.
- One-line file: `l == 1L ||` short-circuits before `lines[0]`, and `.comment_spans("<!-- a -->")` returns `[1, 10]`. A last line holding only `<!--` agrees.
- Character positions: `gregexpr`, `substr`, `nchar` and `str_locate_all` all count characters (`non_ascii` agrees).

No defect beyond the `o + 4L` overlap (second finding).

## Prose claims

Each sentence about comment handling, with its verdict:

**R/rmd.R:46, roxygen of `crd_cit_ext_rmd()`.**
- "A key inside an HTML comment (`<!-- ... -->`) is not read, because pandoc renders nothing there." Overstated: only a one-line or block comment is masked; a comment wrapped across lines of a paragraph, list item or quote is read (the loud design, test line 457). It is also false for the verbatim-container cases of the first finding, where the audit masks keys outside any comment pandoc sees.
- "The comment's text stays in the paragraph, so the paraphrase of a citation beside it is the sentence as written." Holds (test line 445).

**R/rmd.R:215, comment above `.para_keys()`.**
- "A key inside an HTML comment is left out, because pandoc renders nothing there." Overstated, as for the roxygen.

**R/rmd.R:243–257, comment above `.comment_spans()`.**
- "pandoc's rule depends on the block a comment sits in ..." Holds.
- "hides keys only where every block agrees, and reads the rest: a wrong guess then costs a row to review, never a citation dropped unseen." FALSE: first and second findings.
- Bullet "opens and closes (its first `-->`) on one line". Holds as code. The pandoc side is false for `<!--->` (second finding).
- Bullet "its `<!--` starts an unindented line at the start of a block (the first line, or after a blank line), an HTML block that runs to the first `-->`". FALSE inside verbatim blocks (first finding).
- "An `<!--` never closed is text, and so is one escaped by an odd number of backslashes". Holds (`unclosed`, `escaped_*`, `last_open`).

**tests/testthat/test-rmd.R:533.**
- "The comment cases enumerate the constructs that can hold an `<!--` or a `-->`." FALSE: the verbatim containers are tested only with a mid-line `<!--`, and the abrupt closes are untested.

**research/citation-extraction.md.**
- "a comment runs from `<!--` to the first `-->`". Holds, except for `<!-->`/`<!--->`, which close at once.
- "in a top-level paragraph it runs on across lines and blank lines, even from mid-paragraph". Holds (`para_blank` loud).
- "a list item, blockquote, heading, table row or footnote keeps it ...". Holds per the oracle cases.
- "an `<!--` never closed, or escaped by an odd number of backslashes, is text". Holds.
- "So the audit hides a key only where every block agrees that pandoc hides it". FALSE (first and second findings).
- Line 56: "a block comment ... which pandoc reads as an HTML block that runs to the first `-->`, blank lines included". FALSE inside verbatim containers.
- "This runs on the document after code chunks and YAML front matter are blanked, so a `<!--` inside an R string opens nothing." Holds for backtick chunks. It does not hold for `~~~` code, which is not blanked.
- "The real commented-out citations measured above are all of the two hidden kinds." A measured claim; not re-derived.
- "A key inside a comment is masked, not deleted ... `crd_aud_upd()`'s exact join keeps their reviews." Holds (test-audit.R cases).
- Line 73: "It enumerates the constructs that can hold an `<!--` or a `-->` (... raw HTML and LaTeX, code ...)". FALSE (see the test comment above).
- Loud list: holds. Every listed form is a `loud` case.
- Silent list: incomplete. It lacks the first finding's verbatim-container forms, the stripper misreads (`fourtick`, `inline_tick_lines`), `<!--->`, and a block-opening `<!-->`/`<!--->`.
- Line 95: "a block comment whose first `-->` sits inside a code chunk ...". Holds.

**NEWS.md:3.**
- "The audit no longer reads a citation inside an HTML comment (`<!-- ... -->`), which pandoc does not render." Overstated: a wrapped multi-line comment is still read (loud).
- "Measured on 106 real chapter files, that was the only place the audit's citation keys and pandoc's differed; a few rarer forms still differ ..., none of them found in those chapters". Holds as a measurement.
- "A commented-out citation's row leaves the audit at the next `crd_aud_upd()`". Holds only for the masked forms. A citation commented out across wrapped lines keeps its row (loud, harmless).

**README.Rmd:154 (and README.md).**
- "A citation inside an HTML comment is not audited, because pandoc does not render it." Overstated (loud direction).
- "Measured on real reports, the audit reads the citation keys pandoc renders, apart from a few rare forms such as an email address in prose." Holds as a measurement.

**vignettes/citation-audit.Rmd:35.**
- "A citation inside an HTML comment is not audited, because pandoc does not render it." Overstated (loud direction).

**CLAUDE.md, bullet "The audit reads the keys pandoc renders".**
- "Measured on 106 real chapter files, the regex and pandoc's `Cite` elements differed only inside HTML comments." Holds.
- "it masks a key inside a comment only where pandoc hides it whatever the block (`.comment_spans()`: ... one line, or a block comment starting an unindented line after a blank line)". FALSE (first and second findings).
- "it leaves the comment's text in the paragraph ...". Holds.
- "The forms that still differ from pandoc are tabled in the research note; the oracle test asserts each still does." Incomplete: the forms above are neither tabled nor asserted.

Public-repo check: no added line outside `planning/` names a local host, path, private repo or client. The data-raw script prints keys and counts only.

index, diff and changed files read from file
