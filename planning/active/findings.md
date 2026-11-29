# Findings — Backlog move 5: sentence rows and grouped review (#65, #63, #64) (#67)

## Issue context

**If we do it:** each claim a source supports is checked on its own sentence, and a multi-citation claim is reviewed as one unit: its sources side by side, one-action batch marking, and a flag when its sources disagree. Reloading the CSV keeps both the other session's results and the reviewer's unsaved edits. **If we never do:** two claims citing one source in a paragraph share one verdict, and a claim whose sources disagree looks like any other row.

Planned from `planning/backlog.md`. Run `/planning-init <this issue>`: one phase per batch, one PR. If the plan finds a batch, or one of its members, is more than one PR's work, it carries the first piece and files each other piece as its own issue naming move 5.

### Batch 11: Sentence rows

**Why here:** it changes the row shape batch 12 groups, and a downstream report's audit with it. **Touches:** `R/rmd.R`, `R/sentence.R`, `R/audit.R`, `tests/testthat/test-rmd.R`, `tests/testthat/test-sentence.R`, `tests/testthat/test-audit.R`. **Gate:** one row per (sentence, key) rewrites every multi-sentence paraphrase stored in an audit. Decide how `crd_aud_upd()` carries the joined rows' reviews (move 2's upgrade path is the precedent), and whether `claim_group` keys on the sentence.

| issue | title |
|---|---|
| #65 | One audit row per sentence when a key is cited in several sentences of a paragraph |

### Batch 12: Grouped review

**Why here:** one review-app module and one test file, built on the claim groups batch 11 settles. **Touches:** `R/review.R`, `R/audit.R`, `tests/testthat/test-review.R`, `tests/testthat/test-score.R`, `vignettes/citation-audit.Rmd`. **Gate:** the group risk flag's column and values (stored data), the grouped view's layout, and what keys an unsaved edit for re-apply.

| issue | title |
|---|---|
| #63 | Grouped review of multi-citation claims: grouped view, batch actions, group risk flag |
| #64 | Review app: reload and re-apply unsaved edits when the CSV changed on disk |

No comments on #67, #65, #63 or #64 when read on 2026-11-29.

### #65, the member this PR carries

`crd_sent_ext_key()` returns every sentence of its input that cites the key, joined into one
string. `crd_cit_ext_rmd()` passes it a whole paragraph (#36). So in

```
Beaver dams raise water tables [@jones2019]. Sediment settles behind them [@jones2019].
```

`jones2019` gets one row whose paraphrase holds both sentences. `crd_aud_fill_src()` then finds
one best passage for the pair. Proposed: one row per (sentence, key) occurrence, with two things
needing care: existing audits hold the joined paraphrase, so `crd_aud_upd()` needs a way to
carry their reviews across; and `claim_group` should then key on the sentence, which also stops
a co-cited claim splitting into two groups.

## Measurement, 2026-11-29

A prototype of the per-sentence extractor, run read-only with `pkgload::load_all()` on
`origin/main` at `a079673`, over the chapter Rmd of two downstream reports and the audit CSV each
keeps. The prototype was an inline script and is not committed; Phase 1's property test and
Phase 2's last checkbox reproduce what it measured.

| | report 1 | report 2 |
|---|---|---|
| rows today | 263 | 96 |
| rows per sentence | 273 | 108 |
| rows holding two sentences (none held more) | 10 (3.8 %) | 12 (12.5 %) |
| single-sentence rows whose paraphrase changes | 0 of 253 | 0 of 84 |
| joined text equals its sentences pasted with a space | 10 of 10 | 12 of 12 |
| sentences too short to stand alone among the split rows | 0 | 0 |
| rows already falling back to the paragraph today | 17 | 6 |
| claim groups keyed on text / keyed on sentence identity | 180 / 180 | 68 / 68 |
| claim groups today | 181 | 66 |
| multi-citation groups, today then per sentence | 61 then 68 | 24 then 31 |
| verdicts on the two-sentence rows | none reviewed yet | 1 `yes`, 1 `corrected`, 3 `auto`, 1 `no_match`, 6 blank |
| audit has a `claim_group` column | no | no |
| fresh rows found in the audit by exact (section, key, paraphrase) | 263 of 263 | 73 of 96 |

What it changed: the owner's choice of what a split row inherits was made against these counts,
and `claim_group` kept its text key because the two keyings gave the same groups.

## What the code does now, read 2026-11-29

- `crd_sent_ext_key()` (`R/sentence.R`) splits with `strsplit(perl = TRUE)`, keeps the fragments
  citing the key, pastes them with a space, and returns the whole input when that is under 40
  characters or starts lower-case or with markup. The split consumes the period between two
  sentences, so the joined form of `A [@k]. B [@k].` is `A [@k] B [@k].`: the old joined text
  cannot be split back into its sentences, which is why the update recognises it by text the
  scan computes, not by re-splitting what the audit holds.
- R's `strsplit()` searches the remainder of the string after each split, so a lookbehind at the
  start of a remainder does not see the characters before it. `gregexpr()` on the whole string
  can therefore find different split points. The plan keeps the same `strsplit()` call and
  locates each fragment by a forward fixed search for that reason.
- `.cit_ext_rmd()` (`R/rmd.R`) writes one row per (paragraph, key) with `legacy_paraphrase`, a
  list of `crd_sent_ext_key(lines[l], key)` for each line the key sits on.
- `.aud_scan()` (`R/audit.R`) dedupes on (section, key, paraphrase), uniting `legacy_paraphrase`.
- `crd_aud_upd()`: exact join; then, only when the audit has no `claim_group` column, the line
  upgrade over rows whose `.legacy` is not identical to their paraphrase; then the fuzzy pass
  over rows with no `.row`, leaving out the line-upgrade rows.
- The line upgrade re-decides a row the exact join matched: it blanks every manual column, then
  restores only what a person decided. A row wrongly counted as a line-upgrade row therefore
  loses its machine verdict and `abstract_check`. `identical(character(0), paraphrase)` is
  `FALSE`, so a row with an empty `.legacy` would be counted as one unless the test changes.
- `.claim_group_stable()` gives each claim, in document order, the number most of its rows
  carried unless an earlier claim took it, else the next unused number. A split row's first
  sentence therefore keeps the joined row's number with no change to the function.

## Why `.legacy` and `.wider` are kept apart

Every text an older cred wrote for a key is one of two things for a given sentence row. It holds
this sentence alone (a line upgrade, where any human verdict the lines agree on is carried), or
it holds this sentence with another sentence citing the key (a split, where only `yes` is
carried). Both real audits are the second kind reached through the first kind's door: written
before 0.11.0 from one-line paragraphs, their old row is at once the line's text and the joined
paragraph's text. If the line upgrade saw those rows, the first sentence would take the old row
whole, a `no` included, and the second would be reported as a conflict.

## Phase 1, 2026-11-29

- The plan gave the `.sent_frags()` fixture's starts as 1, 36 and 69. For
  `X Dams hold water [@k]. Dams hold water [@k]. Third sentence here.` they are 1, 25 and 47
  (measured with `regexpr()`); a search from the start of the string finds the second fragment
  at 3, so the fixture still separates a forward search from one that is not. The test asserts
  1, 25, 47.
- `setup_two_line_upd()` re-fixtured as one sentence over two lines
  (`... lower reaches [@k], and fine sediment` / `from roads was the main source [@k].`): all
  seven of its tests pass with their expectations unchanged. Three of them (the round-3 tests)
  write the Rmd again with a one-word edit; those rewrites took the new fixture's lines with the
  same edit, which is fixture, not expectation.
- After Phase 1, `devtools::test()` reads `[ FAIL 0 | SKIP 2 | PASS 1415 ]` (1370 before).
  No existing test outside the replaced `test-rmd.R` expectation and the re-fixtured helper
  needed a change, as the review's prototype found.

## Errors Encountered

| Error | Resolution |
|-------|------------|
