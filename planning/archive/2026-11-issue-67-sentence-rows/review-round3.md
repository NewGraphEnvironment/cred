# Code-check round 3, branch 67-backlog-move-5-sentence-rows-and-grouped (base origin/main a079673, HEAD 21b3280)

## Checklist read

- **code-check.md** (38 H3): read the prose of all 14 under `## Mechanisms` (tables skipped).
  Not read: the 24 under Rules that stand alone, Security, and Spreadsheets and PDFs (no tool or
  shape of theirs in this diff).
- **code-check-r.md** (134 H3): read 6 in full: "Read-back shape must match write-back shape";
  "CSV whitespace: `trim_ws` and `strip.white` do not do what the name suggests"; "`match()`
  treats NA as a matchable VALUE, so two unknowns join to each other"; "Cross-function
  consistency for label/string normalization"; "`data.frame()` recycles a scalar against a
  zero-length column"; "`paste()` with a zero-length argument returns length ONE, not zero".
  Index lines only for the rest. Not read: 128.
- **code-check-shell.md** (75 H3): read 0 (no shell in the diff). Not read: 75.
- **code-check-spatial.md** (99 H3): read 0 (no spatial code). Not read: 99.

## The mechanism behind rounds 1 and 2

The fuzzy pass never knows which old row an edited sentence came from. It infers it from
proxies: the token score (round 1), the key's citation count ("wider") and, since round 2, text
containment. The only thing that stops a review moving onto a sentence its reviewer did not
judge is the **contest**: every sentence that resembles a row wants it, so a row two sentences
want goes to neither. Each fix changed one of two lists that only agreed by accident: the
sentences allowed to want a row, and the rows each sentence may take. Round 1's fix removed
fell-back sentences from the first list (`next` at R/audit.R:453) while leaving their old rows
free in the second; whenever the citation-count proxy then reads that row as "not wider" for a
sibling, nothing contests it any more.

Cases, by new row (N) and old row (O), as the code at HEAD treats them:

| new row | old row it is scored against | HEAD | right? |
|---|---|---|---|
| informative, cites k once | its own sentence row | taken if best, and every wider row fitting as well holds its text | yes |
| informative, once | its list item's paragraph row (wider) | blocked, contested | yes (round 1) |
| informative, once | a 0.11-0.13 joined row, or its own old row citing twice (wider) | blocked; third rows not taken | yes (round 2) |
| informative, **now citing k as often as its paragraph's old row did** | that paragraph row, whose own sentence fell back and is skipped | **taken, uncontested** | **no: finding 1** |
| informative, any count, **added since** | a fell-back single-sentence row whose paragraph it joined | **taken, uncontested** | **no: finding 1** |
| fell back, paragraph's other sentences cite k | anything | wants nothing (`next`); resembled rows named if no one takes them | yes, only if no one else can take them |
| fell back, alone in citing k | its own paragraph row | taken if best | yes |

## Findings

- **[severity: bug]** R/audit.R:453 with R/audit.R:463-475 — a fell-back sentence whose new
  paragraph cites the key in another sentence wants nothing (round 1's fix), so its own old row
  is free and nobody contests it. Any other unmatched sentence for which that row is not "wider"
  (it cites the key no more often than the sentence does) then takes it outright: a paragraph
  row holds every sibling's text, so it scores at least as high as the sibling's own row and,
  being earlier, wins `which.max`. The review lands on a sentence its reviewer did not judge,
  and **nothing names the moved review**. Three reproductions on a scratch worktree of HEAD
  (section `intro`, key as in the tests, `crd_aud_upd()` at its defaults), each checked against
  b3ad188 (before round 1's fix):
  1. Steady state, an audit this branch wrote: list item `- s1 s2` (rows: the item, which s1
     fell back to, `no` + note; s2, `yes`). s2 gains a second citation of the key. **HEAD: s2
     takes the item row's `no` and its note**; the only warning names s2's own `yes` as not
     carried. b3ad188: both rows unreviewed, `no` named as contested, `yes` named. The same with
     a plain paragraph whose first sentence is under 40 characters.
  2. Steady state: list item `- s1` alone (row `no` + note). A new sentence resembling s1 is
     added to the item. **HEAD: the new, never-reviewed sentence takes `no` and the note, with
     no warning at all.** b3ad188 names the `no` as contested. Test 15's stated rule ("contested
     and named when the new sentence resembles it") does not hold here.
  3. First update of a 0.11-0.13 audit: paragraph `A [@k]. See also [@k].` held as one joined
     row (`no` + note). A gains a citation of the key; the short sentence falls back and is
     skipped. **HEAD: A takes the joined row's `no` and note, no warning.** Gate decision 2 says a
     `no` on several sentences never crosses a split; b3ad188 names it. The plan's one accepted
     carry ("the other sentence is deleted and this one gains a citation") does not cover this:
     the other sentence is still there.
  Round 1's and round 2's fixtures all have the sentence citing the key once, so the paragraph
  row is always wider for it and the missing contest is never exercised. One possible direction,
  to be checked against round 1's fixture (where the fell-back sentence's score on the sibling's
  own row is also above 0.4, so registering every row it resembles would contest that row and
  bring round 1's defect back): let the skipped fell-back sentence still register a blocked
  want for its best-fitting row, so that row is contested rather than free.
  - **Rule:** code-check.md "A proxy is not the property" ; code-check.md "A fixture that cannot reach the failure mode"

Also checked, no finding: the split step's ancestor, piece and `kept_whole` handling (an
unchanged paragraph's fell-back row can be an ancestor only of a sentence whose own row the
audit lacks); `.wider` texts cannot equal a branch-written sentence row (the joined form drops
the period between sentences); the containment test (`grepl(fixed = TRUE)`, an empty rival set
is `all()` TRUE, NA paraphrases excluded from candidates); `over` and `want` disjoint per row;
`min_similarity = 0` with every candidate wider; `.n_cite` never 0 (key and matcher agree,
trailing punctuation stripped before both); `.collapse_claims()` on a zero-row frame; hidden
columns not written by either writer. A wider row already taken by an unchanged sentence can
still block an edited sentence's own row when it fits at least as well; that review is named,
not lost, so it is not listed.

index, diff and changed files read from file
