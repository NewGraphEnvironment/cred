# Code-check round 4 (#72, #73): enumeration of `<!--` / `-->` containers, and round 3's fix

Reviewed HEAD 3919799 against origin/main. All probes ran in a detached worktree of HEAD (and one
of 5456f3c, round 2's tip, to tell regressions from older differences), comparing
`.cit_keys_file()` with pandoc 3.9.0.2's `Cite` ids read with
`--from markdown+autolink_bare_uris+tex_math_single_backslash --to json`, as `cite_oracle()` does.
Keys used: `[@aaaa2020Aaaa]` (A), `[@bbbb2020Bbbb]` (B), `[@cccc2020Cccc]` (C).

## Checklist read

- code-check.md: every H3 under `## Mechanisms`, prose only (A guard that fails toward pass; A
  fixture that cannot reach the failure mode; A proxy is not the property; Verification that reads
  its own output; A guard's scope, escape hatches, and remedies; A fix lands in one of two callers
  that share a harness; Restore the bug and prove the guard fires; A shared working tree, and what
  generators leave in it; A wrapper's exit is not the work; Zero-length, empty, and unset are three
  different things; The probe is broken before the world is; Written data outlives the fix;
  Serialization loses meaning silently; One fact derived twice). Rules that stand alone, Security and
  Spreadsheets sections not read (24 headings).
- code-check-r.md: Long non-ASCII text makes base R extraction crawl; `\<` and `\>` are word
  boundaries in R's default regex; Moving prose into a code chunk hides it from tools that scan the
  document; A `pkg::` call in a test passes `devtools::test()` and fails `R CMD check` if `pkg` is
  undeclared; `system2(stdout = TRUE)` warns on a non-zero exit; A `data-raw/` script must load the
  source tree; `strsplit()` drops a trailing empty field; `match()` treats NA as a matchable VALUE;
  Tests that silently do not run. 9 read, about 129 not read (no tool or shape in the diff).
- code-check-shell.md: none read (the diff has no shell); about 105 headings not read.
- code-check-spatial.md: none read (no spatial code); about 120 headings not read.

index, diff and changed files read from file

## Findings

- **[severity: bug]** R/rmd.R:267 (`contained[j] <- paras[[j]]$kind != "para" || ...`), with the
  claim at R/rmd.R:244-248 and research/citation-extraction.md:44-45 — round 3 made a heading, a
  table row, a blockquote paragraph and a footnote paragraph containers a comment cannot leave, but
  pandoc lets a comment run on out of several of them. Each of these agreed with pandoc at round 2
  (5456f3c) and differs now, always in the direction #72 exists to remove: the audit gives rows for
  citations pandoc hides.
  - ATX heading: `# H <!-- A` / blank / `Para B -->` / blank / `After C`. pandoc: C (its AST holds
    the whole `<!-- ... -->` as a RawInline inside the Header); audit: A, B, C. Same with the close on
    the next line (`# H <!-- A` / `Para B -->`). A line opening with `#` and no space (`#hashtag
    <!-- A` / `more B -->`) is a paragraph to pandoc and a heading to `.rmd_paragraphs()`
    (`is_alone`, R/rmd.R:324): pandoc C, audit A, B, C. A setext heading agrees, only because its
    underline is a break and the line reads as a plain paragraph.
  - Pipe-table body row whose comment closes after the table: `| a | b |` / `|---|---|` /
    `| c <!-- A | d |` / blank / `Para B -->` / blank / `After C`. pandoc: C; audit: A, B, C.
    (A comment closing in a later row, the oracle's `table_row`, does still agree, and so does a
    header-row opener.)
  - Blockquote with a bare `>` line between its paragraphs: `> a <!-- A` / `>` / `> b B -->` /
    blank / `After C`. pandoc reads the quote's inside as its own document, so the comment runs
    across the quote's blank line (AST: one RawInline holding `b [@bbbb2020Bbbb]`); audit: A, B, C,
    because the bare `>` is a break that splits the quote into two contained paragraphs.
  - Footnote with an indented continuation paragraph: `Text.[^1]` / blank / `[^1]: Note <!-- A` /
    blank / `    More B -->` / blank / `After C`. pandoc: C; audit: A, B, C. The research note
    records this reading for a list item's continuation only (that case, `- a <!-- A` / blank /
    `  more B -->`, also regressed from agree to differ, and is the recorded tradeoff).
  The research note's and roxygen's sentence "pandoc parses ... a heading, a table row ... on its
  own, so a comment that opens in one must close in it" is false for headings, false for a body row
  whose comment closes after the table, and false for a blockquote or footnote holding several
  paragraphs.
  - **Rule:** code-check.md "A proxy is not the property"

- **[severity: bug]** R/rmd.R:267 with R/rmd.R:320-326 (`.rmd_paragraphs()` line classes) —
  containers pandoc parses on its own that `.rmd_paragraphs()` does not see as one, so a comment
  that opens in them and closes outside still masks every key up to the `-->`. These silently drop
  rendered citations (the direction the research note calls the costly one). Each also differed at
  round 2; round 3 fixed the same shape for `-`/`*`/`+`/`1.`/`1)`/`#.` lists, pipe rows with a
  leading `|`, quotes and footnotes, and these are the same shape in containers its list misses:
  - Fancy list markers (pandoc's `fancy_lists`, `example_lists`): `a. a <!-- A` / `b. b B -->` /
    `c. c C`, and likewise `i.`/`ii.`, `(a)`, `A)`, `(@)`. pandoc: A, B, C (AST: OrderedList
    LowerAlpha); audit: C.
  - Definition lists: `Term` / `:   Def <!-- A` / blank / `Para B -->` / blank / `After C`, and the
    same with `~`, and two definitions in a row (`:   Def <!-- A` / `:   Def2 B -->`). pandoc: A, B,
    C; audit: C.
  - Simple table: `  a     b` / `----- -----` / `  x <!-- A   y` / blank / `Para B -->` / blank /
    `After C`. pandoc: A, B, C; audit: C (`----- -----` is no break, so the table is one "para").
    A multiline table the same way (`-----` / `  a       b` / `------- -------` / `  x <!-- A  y`
    / blank / `  z       w` / `-----` / blank / `Para B -->` / blank / `After C`): pandoc A, B, C;
    audit C. Pandoc splits cells by column, so even a comment closing inside the table is cut
    (it read a key `bbbb` from `  [@bbbb2020Bbbb] -->` spanning the column edge); the audit masks.
  - Grid table: `+-------+-----+` / `| a <!-- A | b |` / `+-------+-----+` / blank / `Para B -->`
    / blank / `After C`. pandoc: A, B, C; audit: C (a `|` line after the `+---` line joins it, so
    the whole table is one "para").
  - A list inside a blockquote: `> - a <!-- A` / `> - b B -->` / blank / `After C`. pandoc: A, B,
    C; audit: C (one contained quote paragraph, inside which the comment closes).
  - Consecutive footnote definitions with no blank line: `Text.[^1] [^2]` / blank /
    `[^1]: a <!-- A` / `[^2]: b B -->` / blank / `After C`. pandoc: A, B, C (two notes); audit: C
    (one paragraph).
  - **Rule:** code-check.md "A guard's scope, escape hatches, and remedies"

- **[severity: fragile]** R/rmd.R:235-286 (`.comment_spans()`), and data-raw/citation_compare-pandoc.R:27
  — unrecorded members of the recorded "`<!--` in code / math / an autolink" class: places pandoc
  does not read as markdown inlines, where the audit still opens (or misses a close of) a comment.
  None is in the research note's table:
  - `<!--` in a link destination (`[text](http://x.org/<!--) more A -->`), a link title, a
    reference-link definition (`[r]: http://x.org/<!--`), an attribute value
    (`[text]{title="<!--"}`, `<span title="<!--">`), a `<script>` block, a raw LaTeX environment
    (`\begin{tabular}` ... `a <!-- b` ... `\end{tabular}`), and a mid-document YAML block. pandoc
    reads the citations after it; the audit masks them to the next `-->`.
  - The inverse: a comment opened in prose whose first `-->` sits inside a ```` ``` ```` chunk.
    `Para <!-- A` / blank / ```` ``` ```` / `x -->` / ```` ``` ```` / blank / `After B` / blank /
    `End -->` / blank / `Z C`: pandoc closes the comment inside the chunk and reads B, C; the audit
    has blanked the chunk, so its comment runs on to `End -->` and drops B. The comparison script
    feeds pandoc the chunk-blanked file (line 27), so the 106-file measurement could not see this
    form.
  - **Rule:** code-check.md "Verification that reads its own output"

## Round 3's mechanics (part 2): no defect

- Escape counter (R/rmd.R:275): correct. `\<!--` text, `\\<!--` opens, `\\\<!--` text, and a
  backslash ending the previous line does not escape (the `\n` sits between), all agreeing with
  pandoc.
- Rescan: a rejected opener leaves `after` alone, so a later opener inside the rejected region is
  tried (`list_rescan` in the oracle, re-probed).
- A close inside a later open: `a <!-- x <!-- A --> B --> C` gives B, C in both; two and three
  comments on a line and across lines agree.
- NA paragraphs: an opener on a fence line (`::: note <!-- A` / `Text B -->` / `:::`) is read as
  top-level and agrees; a contained opener whose close lands on a break line is text, which agrees.
- Non-ASCII before and inside a comment, on one line and across lines: positions line up (both
  `gregexpr(fixed = TRUE)` and `nchar()` count characters).
- Performance: `substr(full, 1, o - 1)` plus a regex per opener is quadratic, measured on this
  machine: 0.65 s for 500 comments in 252,000 ASCII characters, 10.6 s for 2,000 in 1,010,000, and
  about double with non-ASCII text (1.2 s and 20.5 s). Not a finding at real chapter sizes (tens of
  comments), but `.cit_read()` runs once per chapter on every `crd_aud_upd()` and hook run.

## Enumeration

Verdicts against pandoc 3.9.0.2 at HEAD. "round 2" notes where 5456f3c gave a different verdict.

| construct | probe (lines joined by `/`) | verdict |
|---|---|---|
| top-level paragraph, one line | `Text <!-- A --> more B` | handled |
| top-level paragraph, across lines | `Text <!-- x` / `A --> B` | handled |
| top-level paragraph, across blank lines | `Text <!-- x` / / `A` / / `--> B` | handled |
| block-level comment (`<!--` at line start) | `<!-- A` / / `-->` / / `After B` | handled |
| bullet item `-`, close in item | `- item <!-- A --> B` | handled |
| bullet `*`, `+`, task list, tab after marker, comment leaves item | `* a <!-- A` / `* b B -->` | handled (round 2: differed) |
| bullet, lazy or indented continuation line | `- item <!-- x` / `lazy A --> B` | handled |
| ordered `1.`, `1)`, `#.`, comment leaves item | `1. a <!-- A` / `2. b B -->` / `3. c C` | handled (round 2: differed) |
| ordered `a.`, `i.`, `(a)`, `A)`, example `(@)` | `a. a <!-- A` / `b. b B -->` / `c. c C` | DEFECT (finding 2) |
| nested list | `- a` / `  - b <!-- A` / `  - c B -->` / `- d C` | handled (round 2: differed) |
| list item, comment from first paragraph into continuation | `- a <!-- A` / / `  more B -->` / / `After C` | recorded (continuation read as top-level; round 2: agreed) |
| list continuation paragraph, comment into next item | `- a` / / `  more <!-- A` / / `- next B -->` | recorded (same) |
| list item then lazy `>` line | `- a <!-- A` / `> q B -->` | handled |
| blockquote, one paragraph | `> Quote <!-- A --> ...` | handled |
| blockquote, comment escapes after blank | oracle `quote_escapes` | handled |
| blockquote, lazy continuation | oracle `quote_lazy` | handled |
| blockquote, nested `> >` | `> > a <!-- A` / `> > b B -->` | handled |
| blockquote, paragraphs split by bare `>` | `> a <!-- A` / `>` / `> b B -->` | DEFECT (finding 1; round 2: agreed) |
| blockquote, paragraphs split by a blank line | `> a <!-- A` / / `> b B -->` | handled |
| blockquote holding a list | `> - a <!-- A` / `> - b B -->` | DEFECT (finding 2) |
| blockquote holding a heading | `> # H <!-- A` / `> text B -->` | handled |
| ATX heading, comment closed in heading | `## H <!-- A --> x B` | handled |
| ATX heading, comment runs on | `# H <!-- A` / / `Para B -->` | DEFECT (finding 1; round 2: agreed) |
| `#word` line (not a heading to pandoc) | `#hashtag <!-- A` / `more B -->` | DEFECT (finding 1; round 2: agreed) |
| setext heading `----` / `====` | `Head <!-- A` / `----` / / `Para B -->` | handled |
| pipe table, comment within a cell | `\| c <!-- A --> \| d B \|` | handled |
| pipe table, close in a later row | oracle `table_row` | handled (round 2: differed) |
| pipe table, header-row opener closing after table | `\| a <!-- A \| b \|` / `\|---\|---\|` / ... / `Para B -->` | handled (round 2: differed) |
| pipe table, body-row opener closing after table | `\| c <!-- A \| d \|` / / `Para B -->` | DEFECT (finding 1; round 2: agreed) |
| pipe table without leading pipes | `a \| b` / `--\|--` / `c <!-- A \| d` / / `Para B -->` | handled |
| simple table | `  a     b` / `----- -----` / `  x <!-- A   y` / / `Para B -->` | DEFECT (finding 2) |
| multiline table | `-----` / `  a       b` / `------- -------` / `  x <!-- A  y` / / ... / `-----` / / `Para B -->` | DEFECT (finding 2) |
| grid table, multi-line cell | `\| a <!-- \| b \|` / `\| A --> \| c \|` | handled (by accident: whole table one "para") |
| grid table, comment escapes | `\| a <!-- A \| b \|` / `+---+` / / `Para B -->` | DEFECT (finding 2) |
| footnote, close in note | `[^1]: Note <!-- A --> x B` | handled |
| footnote, escape after blank | oracle `footnote` | handled |
| footnote, indented continuation paragraph | `[^1]: Note <!-- A` / / `    More B -->` | DEFECT (finding 1; round 2: agreed) |
| footnotes back to back, no blank | `[^1]: a <!-- A` / `[^2]: b B -->` | DEFECT (finding 2) |
| footnote def straight after a paragraph | `Text.[^1] x <!-- A` / `[^1]: b B -->` | handled |
| inline note `^[...]` | `Text ^[note <!-- A] more B -->` | handled |
| definition list `:` / `~` | `Term` / `:   Def <!-- A` / / `Para B -->` | DEFECT (finding 2) |
| definition list, close inside definition | `:   Def <!-- A` / `    more B -->` | handled |
| definition list, two definitions | `:   Def <!-- A` / `:   Def2 B -->` | DEFECT (finding 2) |
| line block `\|` | `\| one <!-- A` / `\| two B -->` | handled (round 2: differed) |
| fenced div `:::`, comment escapes the div | `::: note` / `Text <!-- A` / `:::` / / `Para B -->` | handled |
| fenced div, comment inside | `::: note` / `Text <!-- A` / / `More B -->` / `:::` | handled |
| fenced div, opener on the fence line | `::: note <!-- A` / `Text B -->` / `:::` | handled |
| raw HTML block `<div>` | `<div>` / `<!-- A -->` / `</div>` | handled |
| raw HTML `<div>`, comment escapes | `<div>` / `text <!-- A` / `</div>` / / `Para B -->` | handled |
| raw HTML `<pre>` | `<pre>` / `x <!-- y` / `</pre>` / / `Para A -->` | handled |
| raw HTML `<script>` | `<script>` / `var s = '<!--';` / `</script>` / / `Para A -->` | DEFECT (finding 3) |
| raw LaTeX environment | `\begin{tabular}{l}` / `a <!-- b` / `\end{tabular}` / / `Para A -->` | DEFECT (finding 3) |
| raw attribute block ```` ```{=html} ```` | blanked as a chunk | handled |
| mid-document YAML block | `---` / `note: "<!--"` / `---` / / `After A -->` | DEFECT (finding 3) |
| ```` ``` ```` chunk holding `<!--` | `x <!--` inside a chunk | handled (blanked) |
| ```` ``` ```` chunk holding the `-->` of a prose comment | `Para <!-- A` / ... / `x -->` in chunk / ... | DEFECT (finding 3) |
| `~~~` block, indented code, inline code | oracle `tilde_comment`, `indent_comment`, `code_comment` | recorded |
| math `$...$` | oracle `math_comment` | recorded |
| autolink `<http://...>` | oracle `autolink` | recorded |
| link text / image alt | `[text <!-- A](http://x.org) more B -->` | handled |
| link destination, link title, reference definition | `[text](http://x.org/<!--) more A -->` | DEFECT (finding 3) |
| attribute value (`{title=}`, HTML tag) | `[text]{title="<!--"} more A -->` | DEFECT (finding 3) |
| emphasis around an opener | `*a <!-- b* A --> c B` | handled |
| inside a citation bracket | `[see <!-- A; @bbbb2020Bbbb] -->` | handled |
| bookdown text reference `(ref:x)` | `(ref:cap) Caption <!-- A --> B` | handled |
| escape `\<!--`, `\\<!--`, `\\\<!--`, `\` ending the line before | oracle `escaped_*`, `esc3`, `esc_newline` | handled |
| `<!-->`, `<!--->` | oracle `early_close` | recorded |
| nested and repeated comments | `a <!-- x <!-- A --> B --> C` | handled |
| horizontal rules `***`, `- - -` inside a comment | `Text <!-- A` / / `***` / / `Para B -->` | handled |
| non-ASCII before or inside a comment | `Résumé é <!-- A --> B ü` | handled |
