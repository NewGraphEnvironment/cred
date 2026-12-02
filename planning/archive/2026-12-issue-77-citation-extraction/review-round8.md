# Code-check round 8 (#72): the fix commit 0d47594

## Checklist read

- code-check.md, `## Mechanisms`: the opening prose of all fourteen H3s. I read these in full: "A fixture that cannot reach the failure mode", "A proxy is not the property" and "A guard's scope, escape hatches, and remedies". Also "Documentation Staleness".
- code-check-r.md, for the tools this commit uses:
  - "`\<` and `\>` are word boundaries in R's default regex, not escaped `<` and `>`": the new class `[ \t\f]` escapes neither `<` nor `>`. `\t` and `\f` are R string escapes, so the bracket holds literal control characters, which holds.
  - "Tests that silently do not run": the oracle test is `skip_on_cran()`, so I ran it with `NOT_CRAN=true`.
- code-check-shell.md and code-check-spatial.md: nothing in their index applies.

**Method.** I ran everything in a detached worktree of HEAD (0d47594) with `pkgload::load_all()`. The harness runs `.cit_keys_file()` and pandoc 3.9.0.2 through the test file's own `cite_oracle()` on each probe. The worktree is removed.

**Test run.** `test-rmd.R` with `NOT_CRAN=true`: 0 failed, no error, 0 skipped, 200 expectations.

**Oracle counts**, parsed from the test source: 64 agree, 32 loud and 14 silent, 110 in all. This matches review-enumeration.md.

**Mutation.** With `\f` removed from the class, `formfeed_close` goes silent (ours empty, pandoc `aaaa2020Aaaa`). The new case therefore catches the defect.

**Q1, other whitespace after `--`.** Each was tried as `--X>`, `-- X>` and `--XX>`: vertical tab, CR, U+00A0, U+0085, U+1680, U+2002, U+2003, U+2009, U+200B, U+2028, U+202F and U+3000. All **agree**:
- pandoc rejects none of the non-ASCII ones or the vertical tab, and the code does not either.
- A CR mid-line agrees because `readLines()` splits the line there.
- Mixed forms also agree: `--\f\t >`, `--\t<NBSP>>`, `-- <NBSP> >`, `--\v\f>`, `--\f\v>`, `--\f!>`, `--!\f>`, `--\f->`, `--\f-->`, `<!--\f>`, `<!---\f>` and `---\f>`, plus `--\f>` in a list item and in a blockquote.
- No mismatch was found.

**Q2, do the changed fixtures reach their constructs?** Read from pandoc's native AST:
- `formfeed_close`: the comment is text (`Str "\8211\f>"`), and the key is a `Cite`. It reaches the construct.
- `script_block`: a `RawBlock`. It reaches the construct.
- `footnote_label`: now a real `Note` (the label is consumed and the definition attached). It reaches a defined footnote and is silent.
- `script_inline`: reaches a mid-line `<script>` in the source. pandoc reads it as `Plain [Str "Text"]` then a `RawBlock`, not as inline raw HTML.
  - I found no form in which pandoc reads `<script>` as inline: in emphasis, a heading, link text, a blockquote and a lazy paragraph line it is a `RawBlock` every time.
  - So this fixture holds the only mid-line reading pandoc has. The record "one-line `<script>`, as a block or mid-line" holds. Only the case name suggests an inline element. I do not count that as a finding.

**Q3, "Nothing in the set is silent without being recorded".** I probed 20 more one-line contexts.
- Agree: mid-line `<style>`, `<pre>`, `<textarea>`, `<code>`, `<xmp>`, `<iframe>`, `<noscript>`, CDATA, a declaration, a citation suffix, smallcaps, a reference-link label, an example list label, a heading attribute, strikeout, smart quotes and an entity.
- Silent: subscript, an image destination and display math. Each of the three is on the Silent list.
- The counts and the sentence hold for everything probed.

## Findings

- **[severity: fragile]** research/citation-extraction.md:49 ("followed by `--!>` or `--`, whitespace and `>` before its `-->` is text"): "whitespace" is broader than pandoc's rule.
  - Measured on pandoc 3.9.0.2, pandoc does **not** reject a comment for these after `--`: vertical tab, U+00A0, U+0085, U+1680, U+2002, U+2003, U+2009, U+200B, U+2028, U+202F and U+3000. In each case it reads the comment and hides the key. Only space, tab and form feed reject on one line.
  - The code is right (`--[ \t\f]+>`, R/rmd.R:285), and its comment is precise ("spaces, tabs or form feeds", R/rmd.R:256). The research note, which documents pandoc's rule, is not.
  - The risk is the next change. A reader who takes "whitespace" at its word and widens the class to `[[:space:]]` or `\s` would reject comments pandoc accepts. NBSP in particular is common in text pasted from Word. Those rejected comments would make loud rows.
  - Fix: say "spaces, tabs or form feeds" there too.
  - **Rule:** none (it is the writing convention's "State each claim by the code's definition", which is not in the code-check files).

- **[severity: fragile]** research/citation-extraction.md:74-75 ("holds a case for most forms below (not the table column boundaries or the YAML string)"): the parenthetical reads as the complete list of exceptions, and it is not.
  - These listed forms also have no oracle case: an image destination, an image title, subscript, raw inline code, a code span opened earlier, an attribute value on a link, on code or on an HTML tag, `\url{}` and `\cmd{}`. I grepped the oracle for `![`, `{=`, `~<!--`, multi-backtick spans, `\url`, `<span`, `{.` and `{#`, with no hits.
  - Round 7's finding 2 named these forms, and this commit carried only the tables and the YAML string into the sentence.
  - Two of them are measured silent today (subscript and image destination). If pandoc changes direction on either, no test shows it, which is what the sentence promises.
  - Fix: name all the exceptions, or say only "for most forms" with no parenthetical, or add the cases.
  - **Rule:** code-check.md "Documentation Staleness"; code-check.md "A guard's scope, escape hatches, and remedies"

Outside this commit, so not flagged: CLAUDE.md:239 still describes the rejection as "`--!>` or `-- >` before the `-->`". Round 7 named it among the copies of this sentence. It is incomplete (no tab or form feed) rather than wrong.

index, diff and changed files read from file
