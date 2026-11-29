# Task: Backlog move 5: sentence rows and grouped review (#65, #63, #64) (#67)

**If we do it:** each claim a source supports is checked on its own sentence. **If we never do:**
two claims citing one source in a paragraph share one verdict, and the second is verified only if
the passage found for the pair happens to support it.

This PR carries batch 11 (#65) alone. Batch 12 (#63, #64) was split off at the gate and is built
later, on the row shape this PR ships.

## Context

`crd_sent_ext_key()` returns every sentence of a paragraph that cites a key, joined into one
string, and `.cit_ext_rmd()` (`R/rmd.R`) writes one row per (paragraph, key). So in
`A [@k]. B [@k].` the key gets one row holding both sentences, one quote and one verdict.

Measured 2026-11-29 on two downstream reports' Rmd and audits, with a prototype of the
per-sentence extractor run read-only against `origin/main` at `a079673`:

| | report 1 | report 2 |
|---|---|---|
| rows today | 263 | 96 |
| rows per sentence | 273 | 108 |
| rows holding two sentences (none held more) | 10 (3.8 %) | 12 (12.5 %) |
| single-sentence rows whose paraphrase changes | 0 of 253 | 0 of 84 |
| joined text equals its sentences pasted with a space | 10 of 10 | 12 of 12 |
| sentences too short to stand alone among the split rows | 0 | 0 |
| claim groups keyed on text / keyed on sentence identity | 180 / 180 | 68 / 68 |
| multi-citation groups, today then per sentence | 61 then 68 | 24 then 31 |
| verdicts on the two-sentence rows | none reviewed yet | 1 `yes`, 1 `corrected`, 3 `auto`, 1 `no_match`, 6 blank |

Both audits were written before cred 0.11.0 (no `claim_group` column) from Rmd with one paragraph
per line, so their first update runs the old line upgrade and the new split together. That
combination is the common real case, not a corner.

## Decided at the gate

Owner, 2026-11-29, at the plan gate:

1. **Split the move.** This PR carries #65 and releases it. #63 and #64 stay open, the gate
   answers below are written into their bodies, and backlog batch 12 is marked not yet in a move.
2. **A split row inherits `yes` only.** When an old row holding several sentences under one
   verdict becomes a row per sentence: a `yes` goes to each sentence with its quote and page;
   `no`, `corrected` and `context` do not say which sentence they were about, so those rows come
   back unreviewed and a warning names each one; notes go to every row; a machine verdict
   (`auto`, `abstract_match`, `no_match`) is cleared for `crd_aud_verify_all()` to redo.
3. **For #63, not built here:** a stored `group_flag` column written by `crd_aud_score()`, values
   `all_matched` / `mixed` / `none_matched` on every row of a claim citing two or more sources,
   blank on a single-source claim. Matched: `auto`, `abstract_match`, `yes`, `corrected`. Not
   matched: `no_match`, `no`, `NA`. `context` rows are left out of the count.

Owner, 2026-11-29, after the Plan review raised them:

4. **A first sentence that falls back to its paragraph, where the paragraph is exactly what the
   audit already holds** (a list item, or a paragraph starting lower-case or with markup, citing
   one key in two sentences). The first sentence's row keeps its review by the exact join, a
   `no` included, because its text did not change. The second sentence's new row inherits from
   that same old row what any split row does under decision 2: `yes` with quote and page, and
   notes, and nothing else. No warning, since no review is dropped.
5. **A sentence too short to stand alone, whose new row is the whole paragraph while the old row
   was the key's joined sentences, takes notes only**, and its old review is named. The
   paragraph can hold sentences the reviewer never saw in the claim.

Decided in the plan (mechanism), each with its reason:

- **`claim_group` stays one per `(section, paraphrase)`.** With sentence rows the paraphrase is
  the sentence, so the group is the sentence, which is what #65 asks. A separate sentence-identity
  key gave the same groups on both reports (180 = 180, 68 = 68) and would add a hidden column.
  `.claim_group_ids()` and `.claim_group_stable()` are not changed.
- **A sentence too short to stand alone falls back to the whole paragraph**, the rule
  `crd_sent_ext_key()` already applies (under 40 characters, or a lower-case or markup start). The
  paragraph is the same text for every key in that sentence, so co-cited rows stay one group.
- **`crd_sent_ext_key()` keeps its exported behaviour** (the joined sentences). It is what cred
  0.11 to 0.13 wrote, so the update needs it to recognise an old row.
- **An old joined row is recognised by its exact text, never fuzzily, and with no version
  marker.** The previous audit move's thirteen review rounds ended on exact text only; the same
  rule is applied here from the start.
- **What rides with a carried `yes`:** `quote` and `page_or_section`. `candidate_quotes` (JSON of
  one search of the pair) and `abstract_check` are cleared. `claim_type` goes to each row, the
  riskiest where several old rows meet, as the line upgrade does.
- **The fuzzy pass never carries from an old row that cites its key in more places than the new
  row does.** Such a row covered more claims than the sentence wanting it. It counts as resembled,
  so a person's work on it is named.
- **Rows follow citation positions; old texts are classified by `crd_sent_ext_key()`'s own key
  matcher** (review finding 5). That matcher accepts `-`, `.`, `:` or `/` after the key, so it
  reads `[@smith2020-suppl]` as citing `smith2020`, and an old row can hold a sentence the key
  is not cited in. Deciding what an old text held with the matcher that wrote it keeps such a
  row a split ancestor, never a line of the sentence's own.
- **Rows are written in sentence order, then by each key's first position in the sentence**
  (finding 7), so hard-wrapped and one-line chapters give the same audit whatever the order
  inside a bracket.
- **A row with both a wider ancestor and a line of its own takes notes only** (finding 1, the
  review's blocker). Its sentence was judged in two pieces, one of them shared with another
  sentence, so no verdict is carried and every human review among those old rows is named.
- **What the fuzzy guard counts** (finding 4): for the new row, the key's citations in its own
  sentence, from the scan, not in its paraphrase (a row that fell back shows the whole
  paragraph); for the old row, the same matcher over its text. A blocked row still counts as
  wanting the old row, so a second sentence that wants it contests it. The cost: a sentence that
  cited its key twice and now cites it once, and a fell-back row whose paragraph cites the key
  in another sentence, are named for review instead of carried. One case is still carried: the
  other sentence is deleted and this one gains a citation of the key.

## Open decisions

1. **How the similarity match treats rows that hold more than one sentence, and sentences too
   short to stand alone** (raised 2026-11-29 by `/code-check branch`, after six rounds, five of
   them each finding a defect inside the previous round's fix, all in this one place; findings
   in `review-round1.md` to `review-round6.md`). Every fix has been a better proxy for "which
   claim does this old row make", and each round found a new shape where the proxy fails.
   Round 6's two, reproduced: a short sentence lengthened beside a citing sibling loses its
   paragraph row's `no` unnamed; a sentence that stops citing hands its `no` to a short sibling
   and its `context` is dropped unnamed. Options: (a) similarity only between a sentence that
   stands alone and an old row holding one citing sentence, every other unplaced review named;
   (b) keep refining with more rounds; (c) `main`'s comparison for short sentences, accepting
   its mis-carries there.

## Phase 1: Sentence rows from the extractor (batch 11)

Touches `R/sentence.R`, `R/rmd.R`, `R/audit.R` (`.aud_scan()`, `crd_aud_write()`),
`tests/testthat/test-sentence.R`, `tests/testthat/test-rmd.R`, `tests/testthat/test-audit.R`
(one helper's fixture).

What the Plan review changed here: the row order is stated; old texts are classified by the old
matcher; the helper `setup_two_line_upd()` is re-fixtured in this phase, so the phase does not
end with seven red tests; the fragment test can catch a search that is not forward; the scan
carries the citation count the fuzzy guard needs.

- [x] Before building: `bash "$T/skills/_shared/members_check.sh" "$(git remote get-url origin)" 67 "$(git branch --show-current)" --batch 11`
  (T from `soul_published_tree`, loaded as `/planning-init` step 2 loads it). On a non-zero exit
  or any line but `FREE`, build nothing: write the line under `## Open decisions` and stop.
- [x] Tests first, failing:
  - `.sent_frags(text)` returns the fragments `crd_sent_ext_key()` splits and where each starts:
    `substring(text, start, start + nchar(frag) - 1) == frag` for every fragment, and each start
    lies past the previous fragment's end. Fixture:
    `X Dams hold water [@k]. Dams hold water [@k]. Third sentence here.` (starts 1, 36, 69; a
    search from the start of the string gives 1, 3, 69 and passes the first assertion alone).
  - Two sentences of one paragraph citing one key give two rows, each holding its own sentence,
    each `line_num` the line of that sentence's own citation. This replaces the expectation of
    the test "a key cited in two sentences of one paragraph gets both, at its first line".
  - `A [@a; @b]. B [@a].` gives three rows, in sentence order then by position in the sentence;
    the two rows of the first sentence share a paraphrase.
  - The "hard-wrapped and one-line-per-paragraph chapters give the same audit" test gains a
    fixture whose bracket lists the twice-cited key first (`[@jones...; @smith...]`), where a
    loop over keys and then sentences orders the two layouts differently.
  - Two narrative sentences (`@smith2020Xxxx documented ... @smith2020Xxxx also found ...`) give
    two rows.
  - A sentence under 40 characters, or starting lower-case, gives the whole paragraph, the same
    text for every key it cites; two such sentences of one key give one row.
  - `[@smith2020]` in one sentence and `[@smith2020-suppl]` in the next: `smith2020` gets one
    row holding the first sentence only, and its hidden wider text is the two sentences joined,
    as cred writes them today.
  - For every (paragraph, key) with one citing sentence, the paraphrase equals
    `crd_sent_ext_key(paragraph, key)`. The fixture is the test's own: the vignette's toy
    chapter lines (they are inline `writeLines()` calls in the vignette, not files) and a
    wrapped chapter. 0 of 337 such rows changed in the measurement.
  - `crd_cit_ext_rmd()` returns `line_num`, `citation_key`, `paraphrase` only, and the CSV
    `crd_aud_write()` writes has no column starting with a dot or named for a hidden column.
- [x] `R/sentence.R`: lift the split out of `crd_sent_ext_key()` unchanged into `.sent_frags()`
  (the same `strsplit()` call; starts located by a forward fixed search from the previous
  fragment's end), its key matcher into `.sent_cites(frags, key)`, and its fallback test into
  `.sent_informative()`. `crd_sent_ext_key()` calls all three; every existing test in
  `test-sentence.R` passes unedited.
- [x] `R/rmd.R`, `.cit_ext_rmd()`: one row per (sentence, key), in sentence order then by the
  key's first position in the sentence. Each citation is assigned to the fragment its position
  falls in. Per row: `paraphrase` (the trimmed sentence, or the paragraph when the sentence is
  not informative), `line_num`, and four hidden columns:
  - `wider_paraphrase`: texts an older cred wrote that hold this sentence with another sentence
    it read as citing the key. `crd_sent_ext_key(p$text, key)` whenever it differs from the
    row's paraphrase (the 0.11 to 0.13 row). And, for each line this sentence has a citation of
    the key on, `crd_sent_ext_key(lines[l], key)` when `.sent_cites()` finds the key in more
    than one of that line's fragments (the pre-0.11 row of that line).
  - `legacy_paraphrase`: `crd_sent_ext_key(lines[l], key)` for every other line this sentence
    has a citation of the key on. For a key cited in one sentence this is exactly today's value.
  - `fell_back`: the sentence was not informative, so the paraphrase is the paragraph.
  - `n_cite`: how many times the sentence itself cites the key, by `.sent_cites()`'s pattern.
  Duplicate (key, paraphrase) rows within a paragraph collapse to the first: the lists united,
  `fell_back` true if any was, `n_cite` the smallest.
- [x] `R/audit.R`: `.aud_scan()` carries `.legacy`, `.wider`, `.fell_back` and `.n_cite`,
  collapsing a sentence repeated in a section by the same rule; `crd_aud_write()` drops all
  four. `claim_group` is computed as now.
- [x] `tests/testthat/test-audit.R`: `setup_two_line_upd()` cites one key in two sentences on two
  lines, but its seven tests are about two lines, not two claims, and they are the only tests of
  the agreeing-lines carry, the quote and page joins and the riskiest `claim_type`. Re-fixture
  it as one sentence over two lines (`... lower reaches [@k], and fine sediment` /
  `from roads was the main source [@k].`) with every expectation unchanged. Record in
  `findings.md` any of the seven that cannot hold on the new fixture, and why. Under the review's
  prototype these seven were the only failures in `test-audit.R` (50 of 57 passed untouched),
  and no test failed in `test-sentence.R`, `test-matching.R`, `test-review.R` or `test-score.R`.
- [x] roxygen for `crd_cit_ext_rmd()` (one row per sentence and key, and the row order),
  `crd_sent_ext_key()` (what still uses the joined form) and `crd_aud_write()`;
  `devtools::document()`.

## Phase 2: `crd_aud_upd()` carries reviews across the split (batch 11)

Touches `R/audit.R` (`crd_aud_upd()`), `tests/testthat/test-audit.R`.

Order inside `crd_aud_upd()`: exact join (unchanged), **split step (new)**, line upgrade
(pre-0.11 audits only, as now), fuzzy fallback.

What the Plan review changed here: a row judged in two pieces takes notes only (its blocker);
the fuzzy guard says what it counts and still contests; five tests had fixtures that could not
fail and are re-specified (5, 8, 9, 11 and the restore-the-bug table); the enumeration's end
states are complete; six promised outcomes gain a test.

- [x] Before building: the member re-check of Phase 1, same command and same stop.
- [x] Tests first, failing. Each builds an audit by hand in the old shape, as
  `setup_wrapped_upd_test()` does:
  1. An audit with `claim_group`, a joined row `yes` with quote, page, notes, `claim_type` and
     `abstract_check`: two rows, each `yes` with that quote, page, notes and `claim_type`;
     `candidate_quotes` and `abstract_check` blank; no warning; the message counts the split.
  2. The same with `no`, with `corrected`, with `context`: both rows unreviewed with no quote,
     the notes on each, one warning naming `section: key (verdict)`.
  3. The same with `auto`, `no_match`, `abstract_match`: both rows blank, `quote`,
     `page_or_section`, `candidate_quotes` and `abstract_check` cleared, no warning.
  4. Notes and no verdict: the notes on each row, no warning.
  5. Groups, with `[@a; @b]` then a second sentence citing `@a`: the co-cited rows share a
     group, the two sentences' groups differ, no number is used twice, and each number is one
     the audit held or above its largest. Not the numbers themselves: which sentence keeps the
     joined row's number depends on the bracket's order and length (1, 1, 3 for `[@a; @b]`;
     1, 1, 2 for `[@b; @a]`; 2, 2, 2, 1 for `[@a; @b; @c]`).
  6. An audit with no `claim_group`, Rmd one paragraph per line, joined row `no`: carried to
     neither sentence and named once, not once per warning.
  7. No `claim_group`, hard-wrapped, a line holding two sentences of the key and a third
     sentence citing it on a line of its own: the line's `no` goes to neither of its sentences;
     its `yes` goes to both; the third sentence keeps its own line's review either way.
  8. A sentence judged in two pieces. No `claim_group`; line 1 cites the key and runs on, line 2
     ends that sentence with a second citation and holds a second sentence citing the key; old
     rows are the two lines. With line 1 `no` and line 2 `yes`, and again with both `no`: the
     first sentence's row is unreviewed, holds both lines' notes, and both reviews are named.
     The review's blocker: as first written, the row took line 2's `yes`.
  9. Two old rows that both hold a sentence (it repeats in two paragraphs of a section), one
     `yes` and one `no`: no verdict is carried.
  10. Paragraph edited since the audit was written, so the joined text no longer matches, and
      the second sentence no longer cites the key: the first sentence takes nothing from the
      joined row, `yes` or `no`, and the review is named. The fixture must leave one row wanting
      the old row; with both sentences still citing the key the existing contest rule already
      carries nothing, and the test would pass without the guard.
  11. The guard's two other shapes. The first sentence edited by a word while the second, under
      40 characters, falls back to the paragraph: the fell-back row does not take the joined
      row's `no`. And the first sentence gains a second citation of the key while the second is
      unchanged: neither takes it, and it is named as contested.
  12. Steady state. An audit the branch wrote holds two rows for the two-sentence paragraph. A
      second `crd_aud_upd()` with no Rmd change writes a file byte-identical to the first
      update's and warns nothing (the first update after `crd_aud_write()` adds two columns, so
      it is not the comparison). An edited sentence of a two-sentence paragraph keeps its own
      row's review by the fuzzy pass, and the other sentence's row is untouched.
  13. Gate decision 5: a sentence that fell back to the paragraph, whose old row was the joined
      sentences, takes notes only, and its old review is named.
  14. Gate decision 4: a list item citing one key in two sentences, old row the whole item. The
      first row keeps the old row's review by the exact join; the second sentence's row takes
      `yes` with quote and page, and notes, and nothing from a `no`; no warning.
  15. A sentence citing the key is added after a sentence that another sentence already follows
      in a current audit: the first row keeps its review by the exact join and the new row is
      unreviewed. Stated beside it, not tested as a promise: a sentence added after a
      paragraph's last sentence changes that sentence's paraphrase (the split consumes its
      period), so its review moves by the fuzzy pass, and is contested and named when the new
      sentence resembles it. That is today's behaviour for any row.
  16. The CSV `crd_aud_upd()` writes has exactly the columns it had, plus the manual columns the
      update adds: no hidden column leaks.
  17. A table-driven enumeration, committed this time: verdict (4 human, 3 machine, notes only)
      by audit age (no `claim_group`, with it) by Rmd (wrapped, one line) by edit (none, the
      other sentence, this sentence). Each old row's human verdict ends in exactly one of:
      carried by the exact join, by the line upgrade, by the fuzzy pass, or by the split (`yes`
      only); named in a warning as not carried; named as contested; or dropped because its
      sentence is gone. Its notes are tracked apart from its verdict, since a `no` can be named
      while its notes are carried. No verdict lands on text the reviewer did not see.
- [x] Split step. For each new row no join matched whose `.wider` is not empty, its ancestors are
  the existing rows of the same section and key whose paraphrase is exactly one of its `.wider`
  texts, and which the exact join did not take, except that an ancestor the exact join gave to a
  row of the same paragraph still serves (gate decision 4). An ancestor serves every sentence
  that names it, then is marked used. A row with no ancestor is not settled and goes on to the
  later passes as it would today. A row with an ancestor:
  - takes `yes`, `quote` and `page_or_section` only when every ancestor holds `yes`, it did not
    fall back (gate decision 5), and it has no `.legacy` text other than its own paraphrase;
  - otherwise is left unreviewed, and every human verdict among its ancestors, and among the
    old rows holding exactly one of its `.legacy` texts, is named and those rows marked used;
  - takes the notes, `claim_type` (the riskiest) and group number of those old rows either way;
  - is settled: its `.row` is set, so neither later pass touches it.
- [x] Line upgrade: a row the split step settled takes no part, and a row is a line-upgrade row
  only when `.legacy` holds a text other than its own paraphrase (an empty `.legacy` is not one;
  as written today it would be, and would clear the row's machine verdict). Nothing else in that
  block changes, and after Phase 1's re-fixture its existing tests pass unedited.
- [x] Fuzzy guard: when the old row a new row fits best cites the key more times (by
  `.sent_cites()`'s pattern over its text) than the new row's `.n_cite`, nothing is carried and
  nothing else is tried. The old row counts as resembled, and the new row still counts as
  wanting it, so another row that wants it is contested.
- [x] One warning for split reviews not carried, and a count in the closing message.
- [x] Prove each guard fires, recorded as a table in `findings.md`, with fixtures the review
  showed do go red:
  - let the line upgrade see split rows: test 8's fixture with both lines `no` (the first
    sentence takes `no`). Test 6 does not go red for this alone; its rows have an empty
    `.legacy`.
  - treat an empty `.legacy` as a line-upgrade row: a no-`claim_group` audit of a list-item
    paragraph holding `auto` (the verdict is cleared). Tests with `claim_group` never reach the
    block.
  - drop the fuzzy guard: test 10.
  - carry every human verdict across a split: test 2.
  - drop the two-pieces rule: test 8.
  Restore each.
- [x] Run the enumeration's scenarios on `origin/main` in a `git worktree` and on the branch;
  only the scenarios with a multi-sentence key may differ. Where a real audit is at hand, run
  `crd_aud_upd()` on a copy in a temp directory and record rows before and after and where each
  human verdict ended.

## Phase 3: Docs, release notes and bookkeeping (batch 11)

Touches `R/audit.R` (roxygen), `vignettes/citation-audit.Rmd`, `NEWS.md`, `README.md`,
`CLAUDE.md`, `planning/backlog.md`.

What the Plan review changed here: `NEWS.md` has no development heading to write under, and the
vignette's row count is expected to stay.

- [x] Before building: the member re-check of Phase 1, same command and same stop.
- [x] roxygen for `crd_aud_upd()`: the split, what a split row inherits, the warning, and what
  the fuzzy pass no longer carries.
- [x] Vignette: the update passes ("Hard-wrapped lines" and after) gain the split. Re-derive
  every number its prose quotes: the toy chapters are one sentence per paragraph, so "9 citation
  rows from 2 chapters" is expected to stay.
- [x] Grep `R/`, `vignettes/`, `README.md` and `CLAUDE.md` for the sentence, not the instance:
  "paragraph, key", "both sentences", "one row holding both". `NEWS.md` history stays.
- [x] `NEWS.md`: add `# cred (development version)` above `# cred 0.13.0` (there is none), and
  under it: one row per sentence; what the first `crd_aud_upd()` after upgrading does to a row
  that held several; run it before editing the Rmd, then `crd_aud_verify_all()` and
  `crd_aud_score()`. No version change; `Bump: minor` on its own line in the PR body.
- [x] `CLAUDE.md`: the `audit.R`, `rmd.R` and `sentence.R` lines, "Paragraphs, not lines", the
  `crd_aud_upd()` bullet, and Open Issues without #65.
- [x] `planning/backlog.md`: the first line of section 12 becomes `- [x] Not yet in a move`;
  `backlog_moves.sh list planning/backlog.md` still reads the table.

## Validation

- [x] Tests pass
- [ ] `/code-check` clean (once over the branch with `/code-check branch`)
- [ ] PWF checkboxes match landed work
- [ ] `/planning-archive` on completion

How each change is proved:

- **Single-sentence rows do not move:** the property test of Phase 1, and `test-sentence.R`
  passing unedited.
- **No review lands on the wrong claim:** tests 2, 6 to 11 and 13, the enumeration, and the
  restore-the-bug table.
- **The line upgrade is not disturbed:** its existing tests pass with expectations unedited,
  on the helper Phase 1 re-fixtures.
- **Idempotence:** test 12.
- `lintr::lint_package()` 0 lints; `devtools::test()`; `devtools::document()`;
  `pkgdown::check_pkgdown()`; `devtools::check()` with no new note.
- PR body: `Closes #65`, `Closes #67`, `Bump: minor`.
