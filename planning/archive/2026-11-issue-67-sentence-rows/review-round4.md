# Code-check round 4, branch 67-backlog-move-5-sentence-rows-and-grouped (base origin/main a079673, HEAD 4e2888f)

## Checklist read

- **code-check.md** (38 H3): read the prose of all 14 under `## Mechanisms` (tables skipped).
  Did not read the other 24 (Rules that stand alone, Security, Spreadsheets and PDFs): this
  diff uses no tool or shape of theirs.
- **code-check-r.md** (134 H3): read 5 in full: "`$` on a list partial-matches, so a longer
  sibling key answers for a missing one"; "`data.frame()` recycles a scalar against a
  zero-length column"; "`paste()` with a zero-length argument returns length ONE, not zero";
  "`match()` treats NA as a matchable VALUE, so two unknowns join to each other";
  "Cross-function consistency for label/string normalization". Read only the index lines of
  the other 129.
- **code-check-shell.md** (75 H3): read 0, since the diff has no shell. 75 not read.
- **code-check-spatial.md** (99 H3): read 0, since the diff has no spatial code. 99 not read.

## Method

I made scratch worktrees of HEAD (4e2888f) and origin/main, loaded each with
`pkgload::load_all()`, and ran `crd_aud_update()` at its defaults (section `intro`, key
`smithKey2020`). Each case was run on both trees. The "steady" cases use an audit that this
branch's own `crd_aud_write()` wrote, then gave a human verdict to.

## Findings

- **[severity: bug]** R/audit.R:473-497 (the `wider` test and the take), with R/audit.R:459-472
  (the fell-back sentence's `mine`). This is round 3's mechanism, and it is still reachable.
  The pass decides whether an old row "covered more than this sentence" from two proxies: how
  often the row cites the key, and whether its text contains another candidate's text. It
  decides which sentence owns an old paragraph row from how closely that sentence's *current*
  text resembles the row.
  A **fell-back paragraph row** is the row of a paragraph whose only sentence citing the key is
  too short to stand alone, so the row's paraphrase is the whole paragraph. That row covers
  several sentences, but it cites the key once and usually contains no other row of the key.
  So it is "not wider" for any other sentence of the paragraph that now cites the key once.
  It also scores high for that sentence, because the row's text contains it. The only defence
  is the short sentence's `mine` check, which needs the sentence verbatim (`grepl`) or 40 % of
  its tokens. A short sentence has few tokens, often none ("See [@k]."), so adding one word
  or a second source removes the defence. The paragraph row is then uncontested, and the
  other sentence takes its verdict.
  This breaks gate decision 2: a `no`, `corrected` or `context` on a row that held several
  sentences crosses onto one sentence. The review moves onto a claim its reviewer never
  judged, and **nothing is named**: the row counts as used, and the short sentence's new row
  comes back unreviewed. The plan's one accepted carry needs the other sentence deleted and
  the old row joined. Here the old row cites the key once, and the sentence that cited it is
  still there.
  Reproductions:
  - S1 (steady; this branch wrote the audit): `Ponds store fine sediment that would otherwise
    reach spawning beds. See [@k].` gives one row, the paragraph, verdict `no` plus a note.
    The edit adds the key to the Ponds sentence and makes the short one
    `See [@k; @jonesKey2019].`. **HEAD:** the Ponds sentence's row takes `no` and the note,
    the "See" row is unreviewed, and there is no warning. **main:** the paragraph row keeps
    `no`, which is correct for a per-paragraph audit.
  - E3a: the same, with `See [@k].` edited to `See also [@k].`. Same result: `no` moves to
    the Ponds sentence and nothing is named. As a control, E3c leaves the short sentence
    unchanged; it is contested and named, which is correct.
  - E3e: the short sentence edited as in E3a, plus a *new* sentence citing the key that
    rewords the paragraph's first sentence. **HEAD:** the never-reviewed new sentence takes
    `no` and the note, with no warning. This is round 3's finding 1.2, which still happens
    once the short sentence is edited.
  - E3f (a 0.11-0.13 audit, and the same text in the steady state): the list item
    `- Gravel quality declined ... [@k]. Fine sediment ... decline.` is one row, verdict `no`.
    The first sentence always falls back, because of its `-`. It is reworded, and the second
    sentence gains the key. **HEAD:** the second sentence takes the item row's `no`, with no
    warning.

  Where the mechanism reaches: any sentence of a fell-back paragraph that newly cites the key
  (S1, E3a, and E3f, where the list item's first sentence always falls back); a new sentence
  citing the key added to such a paragraph (E3e); and, by the same route, a sentence moved
  out of such a paragraph and given the key. Each needs the short sentence edited in the same
  update. For a short sentence that is a small edit, and with zero tokens any edit will do.

  Why the 66-case enumeration does not reach it: no kind of old row there is a fell-back
  paragraph row whose sentence citing the key is *not* the target. In WIDE_HOLD the target
  also cites the key, so the row is wider, by count or by containment. And no kind of new row
  is a fell-back sibling whose own sentence was edited: in the `item` layout the sibling's
  text never changes, so `mine` always holds through `grepl`.

  One possible direction, to check against all 66: judge ownership and wideness against a
  candidate's sentences that cite the key (`.sent_frags(text)$frag` where `.sent_cites(...) >
  0`), not its whole text. A row whose citing sentences do not resemble the target was
  another sentence's claim, so treat it as wider (blocked). This leaves OWN, NEIGH and TWICE
  as they are (one fragment each). It still lets WIDE_HOLD and WIDE_OTHER through for the
  accepted carry, since their citing text includes the target's old sentence. It blocks the
  fell-back paragraph rows above. It would also block S3, where a short sentence is
  lengthened past 40 characters and takes its old paragraph row's `no` on both trees; it
  would be named instead.
  - **Rule:** code-check.md "A proxy is not the property" ; code-check.md "A fixture that cannot reach the failure mode"

- **[severity: fragile]** R/audit.R:490-491 (`which.max` over the rows that are not wider).
  This behaviour is the same on origin/main, so it predates the branch; it is listed because
  the brief asks about ties. A tie among the best rows that are not wider goes to whichever
  comes first in the file. The new test reverses the order of old rows "since a tie goes to
  the earlier row", but none of its 66 cases produces a tie: OWN scores 9/10 and NEIGH 6/10.
  E1 reproduces it. OWN (`yes`) is `Fine sediment from forest roads was the main source of
  that decline [@k].` NEIGH (`no`) is a deleted sentence, `Mining waste and logging debris
  were the main source of turbidity [@k].` The edited sentence is
  `Fine sediment and logging debris was the main source [@k].`, which scores 4/6 against
  each. With NEIGH first, the edited sentence takes `no` and NEIGH's note, and OWN's `yes` is
  named. With OWN first, it takes `yes`. So file order decides which review lands, against
  CLAUDE.md's "document order decides nothing", and the review that lands on the wrong claim
  is not named. A tie needs heavy rewording and a deleted neighbour, so it is rare. A tie
  among the best rows could take nothing and name both.
  - **Rule:** code-check.md "A fixture that cannot reach the failure mode"

## The 66 cases: what else they leave out (reproduced; no finding)

- **A row that merely contains another row's text is wider, even when it covers less.** E2:
  the section has a paragraph made only of `[@smithKey2020]`, a common way to attribute a
  block quote. Every sentence row citing `[@smithKey2020]` contains that text, so every one
  becomes wider, and an edited sentence never takes its own row. HEAD names the `yes` as not
  carried; main carries it. It moves no review and loses none, so it falls under the accepted
  conservative naming. But it costs a re-review of every edited sentence of that key in that
  section, and it is the same proxy as the finding above.
- **Two edited sentences each closer to the other's old row (a swap).** My construction did
  not swap, because each sentence still fit its own row best, so I can neither confirm nor
  rule it out. On both trees a pair of edits close enough to swap would move both reviews
  with no warning, because each takes a different row and neither is contested.
- **A paragraph of two short sentences, both falling back** (one claim, `.n_cite` the smaller
  count). The paragraph cites the key more often than `.n_cite`, so an edit makes the row take
  nothing, and its review is named through `reached`. This is accepted: a sentence that falls
  back next to other sentences citing the key has its review named.

Also checked, with no finding: `holds` with a single candidate (an empty `vapply` gives
FALSE); `over` and `best` cannot overlap for the same sentence, so one sentence cannot contest
itself; `mine` at `min_similarity = 0` (blocks everything, which is conservative);
`.sentence` survives `.collapse_claims()` and the zero-row frame; the hidden column is not
written (test-rmd.R covers it); `merged$.sentence` on a tibble does not partial-match;
`data.frame(i = i, ...)` is built only when `length(over) > 0`.

index, diff and changed files read from file
