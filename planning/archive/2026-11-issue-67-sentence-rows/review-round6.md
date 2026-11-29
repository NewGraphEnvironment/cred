# Code-check round 6, branch 67-backlog-move-5-sentence-rows-and-grouped (base origin/main a079673, HEAD aef7691)

## Checklist read

- **code-check.md** (38 H3): read the prose of all 14 under `## Mechanisms`, skipping their
  tables. Did not read the other 24 (Rules that stand alone, Security, Spreadsheets and PDFs):
  the diff uses no tool or shape of theirs.
- **code-check-r.md** (134 H3): read 3 in full: "`\<` and `\>` are word boundaries in R's
  default regex, not escaped `<` and `>`" (`.sent_cites()` builds a pattern from a key);
  "`paste()` with a zero-length argument returns length ONE, not zero"; "`data.frame()`
  recycles a scalar against a zero-length column". Read only the index lines of the other 131.
- **code-check-shell.md** (75 H3): read 0; the diff has no shell. 75 not read.
- **code-check-spatial.md** (99 H3): read 0; the diff has no spatial code. 99 not read.

## Method

I made scratch worktrees of HEAD (aef7691) and origin/main (a079673) and loaded each with
`pkgload::load_all()`. For each case I wrote the old chapter, made the old audit with that
tree's `crd_aud_write()`, set the verdicts and notes, rewrote the chapter, and ran
`crd_aud_upd()` at its defaults, with warnings collected. Section `intro`, key
`smithKey2020` (written `k` below). Both worktrees have been removed.

## Findings

- **[severity: bug]** R/audit.R:489-495, with :470-484 (the fell-back branch for a paragraph
  that cites the key elsewhere too). A short sentence's own paragraph row, in an audit this
  branch wrote, **loses its review with no warning** when the short sentence is edited and its
  sibling, which also cites the key, is not.
  - **Mechanism.** That old row is the paragraph (the short sentence fell back to it), and its
    claim is every fragment citing the key: the sibling's sentence and the short sentence. Only
    two things count it as reached: the new sentence's word share in that claim or in the whole
    text (one-sided, 0.4), or, in the fell-back branch, holding the new short sentence word
    for word. An edit to a one- or two-word claim fails both: the new sentence's words are
    mostly new, and the claim it is scored against is mostly the sibling's sentence. The
    sibling is unchanged, so the exact join takes it and it never enters the similarity
    match. Nothing else looks at the row, and `lost` skips it because nobody "resembled" it.
    This is round 5's P5a, fixed through `whole` in the composition where the sibling does not
    cite and still open where it does.
  - **Reproduced.** Old: `Gravel quality declined sharply in the lower reaches of the river
    [@k]. See Smith [@k].` That gives two rows: the first sentence (`yes`) and the paragraph
    (`no`, a note).
    - (V2) Edit the second sentence to `See Smith on how ponds store fine sediment [@k].` It is
      now long, so it goes down the sentence path and scores 1/5 against the claim and the
      whole text. **HEAD:** the row is unreviewed, the note is gone, and there is no warning.
      **main**, on its own audit (one joined row): carries `yes` and the note.
    - (V3) Edit it to `See Jones [@k].` It stays short, so it takes the fell-back shared
      branch: no word-for-word match, and no token in common. **HEAD:** dropped, no warning.
      The same edit with the first sentence not citing (the "alone" layout) is **carried** on
      HEAD, as on main. So whether this review survives depends on whether the sibling cites
      the key.
    - Control: `See also [@k]` expanded to `See also the Smith survey of every pond [@k]` is
      named, because a shared word reaches the row.
  - The paragraph is intact apart from the citing sentence's edit, so the "text simply gone"
    drop does not cover it. This is the steady state: every audit this branch writes holds this
    kind of row for a short citing sentence beside a citing sibling.
  - **Rule:** code-check.md "A proxy is not the property" ; code-check.md "A fixture that cannot reach the failure mode"

- **[severity: bug]** R/audit.R:489-528 (the "alone" path for a fell-back sentence: scored by
  its paragraph, `inside <- logical(length(rivals))` at :523). **A sentence that stopped citing
  the key hands its review to its short sibling** whenever that sibling was a full sentence in
  the old audit. This is the rule test-audit.R:1926 states ("a sentence that stopped citing the
  key does not hand its row to its short sibling"), and it breaks on a composition that test
  does not build.
  - **Mechanism.** Scoring a short sentence by its paragraph lets the paragraph's non-citing
    sentences decide. Round 5 blocks the take only through a wider rival: a wider old row that
    fits at least as well. That row exists only when the short sentence was already short in
    the old audit, so its row was the paragraph, which holds the sibling's text. The guard
    therefore tests "a wider row exists" as a stand-in for "the best row's claim is a sentence
    still in this paragraph, now without the citation".
  - **Reproduced.** Old, written by HEAD: `See also the road surveys of the upper basin by Smith
    [@k]. Fine sediment from forest roads was the main source of that decline [@k].` That gives
    two sentence rows: the first `context`, note1; the second `no`, note2. New: `See also [@k].
    Fine sediment from forest roads was the main source of that decline.` **HEAD:** the one new
    row, whose citation now sits on `See also`, takes **`no` and note2** (the review of the
    sentence that no longer cites the key), and the `context` row is dropped with **no
    warning**. Control, test 1926's own composition (old first sentence already `See also`):
    nothing is taken and both reviews are named. **main**, on its own audit (one joined row
    over both sentences): carries the joined review. So main also carries something, but the
    review it carries covered the citing sentence. HEAD's carries only the other sentence's
    verdict, and the review of the citing sentence's own old row is lost unnamed.
  - **Rule:** code-check.md "A proxy is not the property" ; code-check.md "A fixture that cannot reach the failure mode"

## The enumerations' completeness (question 2)

Both findings are compositions that neither table can build:

- **Old-row kind missing from both tables: a paragraph row this branch wrote for a short
  citing sentence whose sibling also cites the key** (`ctx [@k]. t_old [@k].`, two fragments
  citing, so wider). In the 30-case table OWNP's `ctx` does not cite, and JOINED is a 0.11-0.13
  row. Even with this kind added, the table's one edit (`t_old` to `t_new`) keeps two of
  three words, so it is always reached. Two edit kinds are missing: a short sentence made long
  (V2), and one reworded so it shares no word (V3). Each loses the review unnamed (finding 1).
- **Old-row kind missing: a sentence row whose sentence is still in the new paragraph, but no
  longer citing the key**, beside a short target whose own old row was a full sentence (V4).
  NEIGH, in both tables, is a sentence that is gone, and test 1926 builds this kind only with
  the short target's old paragraph row present, which is what arms the guard (finding 2).
- **Read and reproduced, but not findings:** a one-sentence paragraph `See Smith [@k].`
  expanded to a full sentence with new words is dropped unnamed on both HEAD and main (V2c, the
  one-sided score on main), so it is not a regression. The same short-claim edit in the
  "alone" layout is carried, as on main (V3 alone). Two fell-back sentences of one key
  collapsed into one row take the shared branch (`n_cite` is the minimum), so an edit
  elsewhere in their paragraph names their review rather than carrying it: this is the
  accepted conservative naming.
- **Split step, line upgrade and extractor:** no finding this round. `.sent_cites()` builds
  its pattern from the key, and a `.` in a key reads as any character under `perl = TRUE`. That
  can only over-count citations of a near-identical key: no crash, and the effect is a
  conservative "wider".

index, diff and changed files read from file
