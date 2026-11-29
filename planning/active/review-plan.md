# Plan review of #67, 2026-11-29

Blockers raised: 1
Owner forks: 2

A `Plan` subagent read `task_plan.md` and `findings.md` against the issue, `R/sentence.R`,
`R/rmd.R`, `crd_aud_upd()` and its tests, and the previous audit move's archive. It patched a
literal prototype of the plan's rules into a loaded namespace, in memory, and ran its findings
against it; the working tree was unchanged afterwards (`git status`). Spawned 17:52 UTC, returned
18:10 UTC. Sixteen findings: 1 blocker, 2 owner forks, 13 gaps and acceptance fixes. All are
folded into the plan or written under its `## Open decisions`; none was declined.

"Checked" below is what this session ran itself before acting on the finding, on `origin/main`
at `a079673`. "Reasoned" means the finding was accepted on a line-by-line reading of the plan's
own rule, with nothing run.

| # | category | finding | checked | verdict |
|---|---|---|---|---|
| 1 | Blocker | A sentence spanning two lines, whose second line also holds another sentence citing the key, has a wider ancestor (line 2) and a line of its own (line 1). The split step gave it line 2's `yes` and never weighed line 1's `no`. | Reasoned: the plan's two lists put line 1 in `.legacy` and line 2 in `.wider`, and a settled row skipped the line upgrade. | Folded: such a row takes notes only and both reviews are named (Phase 2 split step, test 8, and a line in "Decided in the plan"). |
| 2 | Gap, owner fork | A list item or markup-led paragraph citing a key in two sentences: today's row is the whole paragraph, the first sentence's new row is too, so the exact join keeps the review and the second sentence's row gets nothing, not even notes. | Probed: `crd_sent_ext_key()` on such a list item returns the paragraph unchanged. | Open decision 1. The plan is written to option (a). |
| 3 | Scope, owner fork | The plan withheld `yes` from a sentence that fell back to the paragraph, narrowing gate decision 2 without recording it as the owner's. | Read. | Open decision 2. The plan is written to option (a). |
| 4 | Gap | The fuzzy guard did not say what it counts. Counting citations in a fell-back row's paraphrase (the paragraph) let it take a joined row's `no`; and a blocked row did not contest, so the other sentence could take it. | Reasoned. | Folded: the scan carries `n_cite`, the sentence's own count; a blocked row still wants the old row; the cost is stated (Phase 1 hidden columns, Phase 2 guard, test 11). |
| 5 | Assumption | `crd_sent_ext_key()`'s matcher accepts `-`, `.`, `:` or `/` after a key, so `[@smith2020-suppl]` counts as citing `smith2020` and today's row holds both sentences. By position the key is in one sentence, so the old row fell in the wrong list. | Probed: the call returns both sentences joined. | Folded: old texts are classified by `.sent_cites()`, the old matcher; the joined text is wider whenever it differs from the row's paraphrase (Phase 1, one fixture). |
| 6 | Gap, Ordering | Seven line-upgrade tests fail after Phase 1, all through `setup_two_line_upd()`, whose fixture is two sentences on two lines. Updating their expectations would remove the only tests of the agreeing-lines carry and the quote, page and `claim_type` joins. | Probed: the helper's two lines read `... [@k]. Fine sediment` / `from roads ... [@k].`, two sentences. | Folded: re-fixtured as one sentence over two lines in Phase 1, expectations unchanged; `test-audit.R` added to Phase 1's files. |
| 7 | Gap | Row order inside a paragraph was not stated; keys-then-sentences orders a wrapped and a one-line chapter differently when the bracket lists the twice-cited key first. | Reasoned. | Folded: sentence order, then position; a reversed-bracket fixture. |
| 8 | Acceptance | Two rows of the restore-the-bug table could not go red: test 6's rows have an empty `.legacy`, and tests 3 and 9 have `claim_group`, so the line upgrade never runs. | Reasoned. | Folded: the table names fixtures that do go red. |
| 9 | Acceptance | The edited-paragraph test passed without the guard: with both sentences still citing the key, the existing contest rule already carries nothing. | Reasoned. | Folded: the fixture leaves one row wanting the old row (test 10). |
| 10 | Acceptance | "By the exact join" was false for a sentence added after a paragraph's last sentence: the split consumes the earlier sentence's period, so its text changes. | Probed: the first sentence comes back without its period once another follows. | Folded: test 15's fixture already has a following sentence; the other case is stated as today's behaviour. |
| 11 | Acceptance | "Byte-identical" cannot hold between `crd_aud_write()` and the first update, which adds two columns. | Reasoned from `manual_cols`. | Folded: test 12 compares the second update with the first. |
| 12 | Acceptance | Which sentence keeps the joined row's group number depends on the bracket. | Probed `.claim_group_stable()`: 1 1 3, 1 1 2 and 2 2 2 1 for the three shapes. | Folded: test 5 asserts the properties, not the numbers. The function needs no change. |
| 13 | Acceptance | The fragment test's substring assertion is satisfied by a search that is not forward. | Reasoned. | Folded: each start lies past the previous fragment's end, on a repeated-fragment fixture. |
| 14 | Acceptance | The enumeration's end states left out the line upgrade, the fuzzy pass and "contested", and a `no` whose notes were carried is in two states. | Reasoned. | Folded: test 17 lists every state and tracks notes apart from the verdict. |
| 15 | Gap | No test for `claim_type` on split rows, `abstract_check` cleared on a carried `yes`, test 7's third sentence, disagreeing ancestors, or leaked hidden columns; three rules unstated. | Read. | Folded: tests 1, 7, 9 and 16; "settled only with an ancestor", the collapse rule and "only sentences with a citation on that line" are stated. |
| 16 | Gap | The vignette's toy chapters are inline, one sentence per paragraph; `NEWS.md` has no development heading; the member-check command had unfilled placeholders. | Checked: `NEWS.md` opens `# cred 0.13.0`. | Folded: Phase 1's property test carries its own fixture; Phase 3 adds the heading; the command is filled in. |

What held, by the review's own probes: no old text landed in both lists outside findings 1, 2 and
5; for a key cited in one sentence the line upgrade is unchanged; the forward search gives
correct starts; gate decisions 1 and 3 are carried and nothing in the plan's Context table is
contradicted by the code.

## Files the plan names

R/sentence.R
R/rmd.R
R/audit.R
tests/testthat/test-sentence.R
tests/testthat/test-rmd.R
tests/testthat/test-audit.R
man/crd_cit_ext_rmd.Rd
man/crd_sent_ext_key.Rd
man/crd_aud_write.Rd
man/crd_aud_upd.Rd
vignettes/citation-audit.Rmd
NEWS.md
README.md
CLAUDE.md
planning/backlog.md
