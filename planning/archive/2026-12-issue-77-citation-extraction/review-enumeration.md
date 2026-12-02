# Code-check enumeration for #77 (ends the loop after round 6)

Round 6 found a defect inside round 5's fix (the one-line scan accepted a comment that
pandoc rejects for `--!>` or `-- >` before its `-->`), so by the stopping rule only an
enumeration ends the loop. One mechanism produced every finding from round 1 to round 6:
a regex over flat text standing in for pandoc's parse tree.

## The candidate set, by construction

After round 5, the mask hides keys only inside a comment that opens and closes on one
line. A citation can then be missed silently in only one way: a single line where the
`<!--` and a later `-->` enclose a key, but pandoc does not read that `<!--` as opening a
comment. Every comment that spans lines is read, so it can only err loud.

So the set is every inline or line-level context in pandoc's markdown reader where `<!--`
might not open a comment. Round 6 built it by construction and probed each row against
pandoc 3.9.0.2: about 45 rows in `review-round6.md`, "Enumeration". The multi-line
contexts were enumerated in rounds 4 and 5 (`review-round4.md`, 68 rows; the round-5
additions) and are loud or agree by design.

## Each member against its source of truth

| round-6 row | verdict now | where it is held |
|---|---|---|
| tokenizer early close (`--!>`, `-- >`, tab, form feed, `--- >`) | agree (fixed after rounds 6 and 7) | oracle `bang_close`, `space_close`, `tab_close`, `formfeed_close`; `dash_bang_ok` agrees |
| inline code (1, 2 or 3 backticks, opened earlier), raw inline code | silent, recorded | oracle `code_comment`; research Silent list "inline code (including raw inline code and a code span opened earlier)" |
| inline and display math | silent, recorded | oracle `math_comment`; research "math" |
| link or image destination | silent, recorded | oracle `link_dest`; research "a link or image destination or title" |
| link or image title | silent, recorded (new) | oracle `link_title`; research |
| angle-bracket autolink | silent, recorded (new) | oracle `autolink_angle`; research |
| attribute value (span, link, code, HTML tag) | silent, recorded | oracle `attr_value`; research |
| one-line `<script>`, as a block or mid-line | silent, recorded (new) | oracle `script_block`, `script_inline`; research |
| inline raw LaTeX (`\verb`, `\url{}`, any `\cmd{}`) | silent, recorded (new) | oracle `latex_verb`; research |
| processing instruction | silent, recorded (new) | oracle `processing`; research |
| superscript, subscript | silent, recorded (new) | oracle `superscript`; research |
| footnote label | silent, recorded (new) | oracle `footnote_label`; research |
| grid, simple or multiline table column boundary | silent, recorded (new) | research (no oracle case: needs a full table) |
| mid-document YAML string list | silent, recorded (new) | research (no oracle case) |
| every other row (entities, escapes, bare URL, email autolink, `<style>`/`<pre>`, pipe tables, strikeout, bracketed span, raw HTML block, reference definitions, header attribute, code-block lines) | agree | round-6 table; escapes in the oracle |

Nothing in the set is silent without being recorded. Oracle as of this record: 110
cases, 64 agree, 32 loud, 14 silent. Round 7 reviewed the round-6 fix and added form
feed to the rejection, the multiline table boundary to the Silent list, and fixtures that
reach a mid-line `<script>` and a defined footnote label.

## Prose claims, each against its evidence

| claim | evidence |
|---|---|
| `?crd_cit_ext_rmd`: a key in a one-line comment is not read; a multi-line comment's key is read | `.comment_spans()` scans only within a line; tests "a comment across lines is read, whatever its block", "a comment inside a paragraph hides its key" |
| NEWS: one-line comments not read; such comments were the only measured difference; a few rarer forms still differ | `data-raw/citation_compare-pandoc.R`: 778 vs 774 before, 774 vs 774 after, all 4 extra keys in one-line comments; research Loud and Silent lists |
| NEWS: a citation commented out on one line leaves the audit at the next update | test-audit "crd_aud_upd keeps the review of a rendered key beside a commented one" (the commented row is gone) |
| README and vignette: same as NEWS, no causal clause | as above |
| `.comment_spans()` header: empty comments, escape, `--!>` rejection, and that an `<!--` pandoc does not read as a comment still opens one | code; oracle `early_close`, `empty_dash`, `escaped_*`, `bang_close`; silent list |
| research: "errs loud, apart from the same-line forms under Silent below" | oracle `loud` and `silent` lists |
| research: "774 and 774 ... re-run after each change" | comparison re-run after the round-6 fix: 774 vs 774 |
| CLAUDE.md bullet: one-line rule, and that the forms which differ are listed in the research note | code; research note |
