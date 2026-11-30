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

## Phase 2, 2026-11-29

### Plan corrections, each with the case that forced it

- **`.legacy` holds every line the sentence cites the key on, shared lines included** (the
  plan put a line holding two citing sentences in `.wider` only). With the lists disjoint, a
  sentence running from a line of its own onto a shared line has only its own line in
  `.legacy`; when the shared line was edited since the audit, the split step finds no ancestor
  and the line upgrade then counted the sentence "covered" by its own line and carried that
  fragment's verdict. `main` names that review. With the shared line in `.legacy` too, the line
  upgrade needs it found and carries nothing. Test: "a sentence whose shared line was edited
  takes no verdict from its own line" (red under the plan's lists, mutation 6).
- **Pieces are `.legacy` texts outside `.wider` that an old row holds** (the plan: "no `.legacy`
  text other than its own paraphrase"). In an audit written by cred 0.11 to 0.13 from
  hard-wrapped Rmd, every sentence has line texts in `.legacy` that no old row holds (that cred
  wrote the paragraph), so the plan's rule would withhold every `yes` there. A sentence is judged
  in two pieces only when an old row holds a piece.
- **A line-upgrade row has a `.legacy` text outside its paraphrase and `.wider`** (the plan:
  outside its paraphrase). Found running the branch on a real audit: an old row held a sentence
  alone; a sentence citing the key has since joined it on its line, so the sentence's only line
  text is shared, and the row became a line-upgrade row, which takes no part in the similarity
  match. `main` carried its `corrected` by that match. Test: "a sentence whose line now holds a
  second citing sentence keeps its review" (red under mutations 2 and 9). With this, `.legacy`
  is never empty, and the plan's empty-`.legacy` concern is covered by the same test.
- "Exactly one end state" for each old review (test 17) is not what the rules give: a `yes` an
  ancestor carries to one sentence and not to its sibling (which fell back, or was judged in two
  pieces) is both carried and named. The enumeration asserts each review is carried or named,
  and that no verdict lands on text its reviewer did not see.
- The enumeration's "seen" check accepts, besides containment and resemblance, an old row whose
  text is one of the sentence's own line texts: the line upgrade's precedent (a pre-0.11 row
  holds the line a citation sat on, which can hold more of the next sentence than of its own).

- **The similarity guard picks its best fit among old rows that do not cite the key more often
  than the sentence** (the plan: when the best fit cites it more often, "nothing else is
  tried"), and **a sentence that fell back to a paragraph whose other sentences cite the key
  takes no part** in the match. Code-check round 1 found that a list item's first sentence falls
  back to the whole item, so its row holds the item's other sentences: in an audit this branch
  wrote, editing the second sentence made that paragraph row its best fit (equal score, earlier
  row), the guard blocked it, and the sentence's own `yes` was lost, on every update, not only
  the first. With a longer first sentence the fell-back row also fit the sibling's row well
  enough to contest it. A row citing more that fits at least as well is still wanted, so
  test 11b's contest holds. Test: "an edited sentence takes its own row, not its list item's
  paragraph row" (red under mutations 10 and 11).

- **Round 2 found two defects inside round 1's fix.** Taking the best fit among the other rows
  fell through to another claim's review whenever the row the sentence came from was wider (a
  0.11 to 0.13 joined row, or the sentence's own old row that cited the key twice): an edited
  sentence took a deleted neighbour's `no`. Now the best other row is taken only when every
  wider row fitting at least as well holds its text, which is round 1's case (the sentence's
  own row inside its list item's paragraph). And with every candidate wider, `min_similarity`
  at 0 indexed an empty vector and errored; a hand-blanked old paraphrase could put `NA` into
  the same test. Tests: "an edited sentence whose old row held another sentence takes no third
  row's review", "a sentence that cited the key twice takes no deleted sentence's review",
  "crd_aud_upd(min_similarity = 0) copes with a sentence whose only old row is wider".

- **Round 3 named the mechanism of rounds 1 and 2:** the similarity match never knows which old
  row a sentence came from and guesses by resemblance, the citation count and containment, with
  the contest as the only stop; each fix changed one of two lists that agreed by accident (the
  sentences allowed to want a row, the rows each may take). Round 1's fix took fell-back
  sentences off the first list, so their old paragraph rows were free: a sibling gaining a
  citation, a sentence added to a list item, or a sentence gaining a citation beside a short
  sibling took that row's `no`, unnamed. Both lists are now closed by construction: an old row
  is wider when it cites the key more often than the sentence **or holds another candidate's
  text**; and a fell-back sentence, judged by **its own sentence** (a fifth hidden column,
  `.sentence`), wants every old row holding or resembling that sentence. Judging it by its
  paragraph's best fit instead contested a sibling's own row when the item's own old row was
  absent (found by the enumeration below, mutation 17).
- **Round 4 found the same mechanism once more:** a paragraph row whose one citing sentence is too
  short cites the key once and holds no other row, so nothing marked it wider, and a sibling
  resembling its non-citing text took its review; and a tie went to the earlier row. Rather than
  a fifth proxy, the comparison itself changed: each row is judged by its own sentence, against
  each old row's **claim**, its fragments citing the key; a row holding two citing fragments is
  wider; a tie takes nothing (without contesting, which cost an older test's sentence its own
  row); and a claim with no words is counted as resembled, so its review is named. The fell-back
  special case of round 3 is gone: a fell-back row is a sentence like any other. One
  expectation moved: a sentence gaining a citation no longer takes a list item's paragraph row
  whose other sentence is gone (two claims), where it did under rounds 2 and 3.
- **Round 5 found two more inside round 4's fix,** with the mechanism: the resemblance score
  is one-sided (the share of the new sentence's words in the old text), and rounds 3 and 4
  shrank both inputs to a short sentence's few words, where one shared word decides. A short new
  sentence took a deleted row's review by one word; a short claim rewritten as a full sentence
  was neither taken nor counted as resembled, so its review vanished; and a word-less sibling
  (`See [@k].`) never contested the joined row it was part of. Now a sentence too short to stand
  alone is scored by its paragraph against whole old texts where the paragraph cites the key
  only in it (as on `main`, and without falling through to a row inside a wider one, which
  would hand a sentence that stopped citing the key its row), and takes nothing where the
  paragraph cites the key elsewhere, contesting every old row holding its sentence word for
  word (round 3's protection, restored) or whose claim its words resemble; and a sentence that
  resembles an old row's whole text counts as having resembled it, so the review is named. Two
  expectations moved to the conservative side: a list item's reworded first sentence whose
  sibling now cites the key has its review named, not carried; and a short claim rewritten as
  a full sentence that claims more has its review named, where `main` carried it.
- **Round 6 found two more inside round 5's fix** (a short sentence lengthened beside a citing
  sibling lost its paragraph row's `no` unnamed; a sentence that stopped citing handed its `no`
  to a short sibling and its `context` was dropped unnamed). That made five rounds in a row
  each finding a defect inside the previous fix, all in the similarity match's guess at which
  claim a multi-claim row makes, so the loop stopped and the choice went to the owner, who
  chose decision 6: **only single claims are matched by similarity** (an old row holding one
  sentence that cites the key once, and a new sentence that stands alone); a short sentence
  never takes, but contests every single claim it holds or resembles; and a review on a row
  holding more than one claim that no join took is always named while its key is still cited.
  The guesses of rounds 1 to 5 (citation counts, containment of other rows, claim fragments,
  `.n_cite`) are gone with it; `.n_cite` is removed from the scan. Costs, each named rather
  than carried, where `main` carried: an edited list item, an edited paragraph whose citing
  sentence is too short, and an edited sentence citing the same key twice, which a joined pair
  from cred 0.11 to 0.13 cannot be told apart from (its machine verdict cleared, a human one
  named). The plan's one accepted carry (a joined row's other sentence deleted and this one
  gaining a citation) is named now too.
- **What ended the loop, an enumeration in three parts.** (1) The single-claim test is the one
  classifier left, so its soundness was enumerated (`single_enum.R`, session scratchpad): every
  row the pre-0.11, 0.11 to 0.13 and this branch's writers produce over 12 paragraph shapes
  (one sentence, a sentence citing twice, two and three sentences, a short first, last or only
  citing sentence, one- and two-sentence list items, an uncited middle sentence, narrative
  citations, a hard-wrapped paragraph), 45 rows, against an independent count of the source
  sentences citing the key that each row covers, located by position: none of the 20 rows
  classified single covers more than one claim, and all 18 rows covering more are classified
  not single; 7 one-claim rows are refused (the sentence citing twice, the short-only paragraph,
  a pre-0.11 line piece), each named or cleared, never carried. (2) Only single rows are
  candidates for a take, by construction (`cand` is built from `single`; mutation 27). (3) The
  two table-driven tests enumerate 142 compositions of old rows an edited sentence can meet,
  and the current tests fail on round 5's code (5 tests).
- **The enumeration tests, as they stand:** `test-audit.R`, "the similarity match takes a
  sentence's own row, and no other claim's": every composition of six old-row kinds (the
  sentence's own row; a paragraph row holding it; a joined row that is its real old row; a
  resembling neighbour; its own row citing the key twice; a paragraph whose one citing sentence
  is short and which held this sentence's words uncited), 14 sets, each in both orders, for the
  edited sentence alone, as a list item's second sentence beside the item's fell-back first
  sentence (as written and edited), and citing the key twice: 112 cases, each kind with its own
  note, so the note a row ends with names the old row it came from. As a script at each commit
  (66 cases then): 8 wrong before round 1's fix (8e96b98), 12 after it (ea942cf), 2 after round
  2's (c19854e). The 112-case test fails on round 3's code (6031427) and round 2's, and passes now.

### Restore the bug: each guard, mutated in a scratch worktree of the branch

`test-audit.R`, 77 tests, run with `testthat::test_file()` against the mutated copy.

| # | mutation | tests that go red |
|---|---|---|
| 1 | the line upgrade sees split rows | 4: joined line row `no`; line holding two sentences; two pieces; the enumeration |
| 2 | an empty `.legacy` (and a shared line's) is a line-upgrade row | 1: a sentence whose line now holds a second citing sentence |
| 3 | no fuzzy guard | 1: a sentence left alone when its sibling stops citing the key |
| 4 | every agreeing human verdict crosses a split | 7, test 2 among them |
| 5 | no two-pieces rule | 1: two pieces |
| 6 | `.legacy` without shared lines (the plan's lists) | 1: shared line edited |
| 7 | a fell-back row's sibling cannot split from the row it kept | 1: list item (gate decision 4) |
| 8 | a fell-back sentence takes a `yes` | 1: falling back takes notes only (gate decision 5) |
| 9 | the line-upgrade test ignores `.wider` | 1: line now holds a second citing sentence |
| 10 | a fell-back sentence standing for a paragraph takes part in the match | 1: list item's edited sentence |
| 11 | the best fit taken over every old row, as `which.max` took it (round 1's defect) | 1: list item's edited sentence |
| 12 | the next-best row taken whether or not the wider rival holds it (round 2's defect) | 2: the two round-2 fall-through tests |
| 13 | no guard on a candidate set that is all wider | 4, the `min_similarity = 0` test among them |
| 14 | blank old paraphrases are candidates | 1: the `min_similarity = 0` test |
| 15 | a row holding another candidate is not wider | 2: sibling gaining a citation; the enumeration |
| 16 | a fell-back row contests nothing (round 3's defect) | 2: sentence added to an item; gaining beside a short sibling |
| 17 | a fell-back row judged by its paragraph, best fit only (round 3, since replaced) | 1: the enumeration |
| 18 | a row judged by its paraphrase, not its sentence | 3, the enumeration among them |
| 19 | an old row judged by its whole text, not its citing fragments (round 4's defect) | 3, the enumeration among them |
| 20 | two citing fragments do not make a row wider | 1: the enumeration |
| 21 | a tie goes to the first row | 1: the tie test |
| 22 | a wordless claim is not counted as resembled | 2, the enumeration among them |
| 23 | a sharing short sentence contests only by its words, not word for word | 2: the word-less sibling; the short-target enumeration |
| 24 | a short sentence alone in its paragraph scored by its own words (round 4) | 2: short new sentence; sentence that stopped citing |
| 25 | a short sentence may fall through to a row inside a wider one | 1: sentence that stopped citing |
| 26 | whole-text resemblance does not count as resembled (round 5, since replaced) | 1: short claim rewritten |
| 27 | rows holding more than one claim are candidates for a take | 8, both enumerations among them |
| 28 | an unplaced multi-claim review is named only when resembled | 8, both enumerations among them |
| 29 | a short sentence may take by similarity | 2: short new sentence; sentence grown short |

Mutation 1 goes red because the split step sets `.row`, which the line upgrade reads as an exact
match and re-decides.

### `main` against the branch, the enumeration's 96 scenarios

Script `enum.R` in the session scratchpad, run on a worktree of `origin/main` (a079673) and on
the branch. The control paragraph (a key cited once) gives identical rows, verdicts and notes in
all 96. The two-sentence key gives one row on `main` and two on the branch. Where they differ:
a joined row's `yes` goes to both sentences while `no`, `corrected`, `context` and machine
verdicts do not (as decided); an edit anywhere in a two-sentence paragraph of a 0.11 to 0.13 or
one-line pre-0.11 audit now names the review where `main` fuzzy-carried it onto the edited
joined row (the guard's stated cost); and a pre-0.11 hard-wrapped paragraph whose other sentence
was edited now keeps the untouched sentence's own line verdict, which `main` dropped.

### Real audits, run on temp copies (the report repos read only)

| | report 1 | report 2 |
|---|---|---|
| rows, `main` / branch | 263 / 273 | 96 / 108 (101 before) |
| rows split from a row holding several sentences | 18 | 14 |
| human verdicts placed as on `main` | 7 of 8 | 10 of 11 |
| the other | one `corrected`, named as contested: the edited sentence and a sentence added beside it both resemble the old single-sentence row; `main` put it on one joined row holding both | one `corrected` on a two-sentence row, named (gate decision 2); its `yes` sibling went to both sentences |

Report 1's 263-row unreviewed copy gives 273 rows, 20 split, no warning.
After Phase 2, `devtools::test()` reads `[ FAIL 0 | SKIP 2 | PASS 1862 ]`.

## Phase 3, 2026-11-29

- The vignette's toy chapters are one sentence per paragraph, so "9 citation rows from 2
  chapters" stands; `devtools::check()` built it: 0 errors, 0 warnings, 3 notes, all three
  present on `main` (`.lintr`, `README.html`, `.data` in `.aud_scan()` and three others).
- `README.Rmd` and `README.md` changed together and the tracked `README.html` was left, as #45
  did.
- `planning/backlog.md`: only section 12's first line changed, as planned. The Moves row for
  move 5 still reads "11, 12" and the Order table's batch 12 row still names #67; the next
  backlog sweep, which places batch 12, rewrites both.

## Errors Encountered

| Error | Resolution |
|-------|------------|
| An all-blank `verified` column reads back logical, so `expect_equal(x, NA_character_)` fails on type | Compare `as.character()` of both sides |
