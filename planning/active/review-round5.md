# Code-check round 5, branch 67-backlog-move-5-sentence-rows-and-grouped (base origin/main a079673, HEAD 4e2aa2d)

## Checklist read

- **code-check.md** (38 H3): read the prose of all 14 under `## Mechanisms`, skipping the
  tables. Did not read the other 24 (Rules that stand alone, Security, Spreadsheets and PDFs):
  the diff uses no tool or shape of theirs.
- **code-check-r.md** (134 H3): read 9 in full: "`strsplit()` drops a trailing empty field, so
  a trailing separator vanishes"; "`paste()` with a zero-length argument returns length ONE,
  not zero"; "`match()` treats NA as a matchable VALUE, so two unknowns join to each other";
  "`data.frame()` recycles a scalar against a zero-length column"; "`$` on a list
  partial-matches, so a longer sibling key answers for a missing one"; "CSV whitespace:
  `trim_ws` and `strip.white` do not do what the name suggests"; "`nzchar(NA)` is TRUE —
  non-empty checks silently pass NA"; "`ifelse()` with an all-NA test returns a logical
  vector, whatever `yes` and `no` are"; "Cross-function consistency for label/string
  normalization". Read only the index lines of the other 125.
- **code-check-shell.md** (75 H3): read 0, since the diff has no shell. 75 not read.
- **code-check-spatial.md** (99 H3): read 0, since the diff has no spatial code. 99 not read.

## Method

I made scratch worktrees of HEAD (4e2aa2d) and origin/main (a079673), loaded each with
`pkgload::load_all()`, and ran `crd_aud_upd()` at its defaults. Each case wrote a
hand-built old audit (section `intro`, key `smithKey2020`, with `claim_group` unless stated)
and a new chapter, and was run on both trees. Both worktrees have been removed.

## Findings

- **[severity: bug]** R/audit.R:454-465 (the `wordless` patch, `tokens` taken from
  `.sentence`, and `.token_score(claim, tokens)`), reaching the take at :494 and the naming
  at :465 and :528-529.
  **Mechanism.** The resemblance score is one-sided: the share of the *new sentence's*
  tokens found in the old row's text. Rounds 3 and 4 shrank both of its inputs to a fell-back
  row's shortest text. On the new side, a fell-back row is now scored by its own sentence
  (`.sentence`), which is under 40 characters by definition. On the old side, a row is now
  scored by its fragments citing the key, which for a fell-back paragraph row is that same
  short sentence. With one to three tokens on either side, the share no longer measures
  resemblance. One shared word gives 0.5 or 1.0, and a faithful rewrite of a short sentence
  gives 0.2. The `wordless` patch covers only one point of this range: an old claim with zero
  tokens. Two effects were reproduced, both against `main`:
  - **P3: a short sentence takes a deleted claim's review, silently.** The old rows are
    `Coho rearing habitat declined sharply after the 2015 flood [@k].` (`no`, a note) and an
    unchanged sentence (`yes`). The first sentence is deleted, and a new paragraph is added:
    `Spawning gravel in the upper basin is mostly intact and well sorted. Habitat maps are in
    [@k].` The short sentence has two tokens (`habitat`, `maps`), and one of them is in the
    deleted row. **HEAD:** the new paragraph's row takes `no` and the note, with no warning.
    **main:** it takes nothing, because main scored the whole paragraph (2/9). The variant
    `... never mapped. See habitat [@k].` (one token, so it scores 1.0) behaves the same.
    The review lands on a claim its reviewer never saw. This is not main's lone-neighbour
    behaviour, because main does not take it.
  - **P5a: a short claim rewritten as a full sentence loses its review, silently.** The old
    fell-back row is `Ponds store fine sediment that would otherwise reach spawning beds.
    See Smith [@k].` (`no`, a note). Its short sentence is expanded to `See Smith on how
    ponds store fine sediment [@k].` and the rest of the paragraph is unchanged. The claim
    is `See Smith [@k]`, so only 1 of the new sentence's 5 tokens is found, a score of 0.2.
    The row is not taken and not `reached`. **HEAD:** the row is unreviewed, the review is
    dropped, and there is no warning. **main:** it carries `no` and the note. This is the
    sentence's own row, and its text is not gone, since the paragraph is intact and the claim
    is still a prefix of the new sentence. So the "text simply gone" drop does not cover it.
    Controls, where HEAD carries correctly: the short sentence gaining one word
    (`See Smith maps [@k].`), and an edit that keeps it short and keeps 1 of 2 tokens.

  Where it reaches: every new row that falls back (as a taker, P3, and as a contestant, in
  the next finding), every old fell-back paragraph row (P5a), and the `reached` naming, which
  depends on the same score. The 112-case enumeration cannot reach it. Its edited sentence is
  always the long `new_one`, so no new-row kind is short, and no old-row kind is a fell-back
  row whose short sentence *is* the edited one (FELL_OTHER's short sentence is never the
  target).
  One possible direction, which I have not checked against the enumeration: score both ways
  (the claim's tokens found in the sentence as well as the reverse) or take their minimum.
  For a fell-back sentence, add verbatim containment both ways. And treat a sentence or claim
  with fewer than about three tokens as the code already treats a wordless claim: it never
  takes a row, and every row it is contained in, or that contains it, counts as reached.
  - **Rule:** code-check.md "A proxy is not the property" ; code-check.md "A fixture that cannot reach the failure mode"

- **[severity: bug]** R/audit.R:461-462 (`if (length(tokens) == 0L) next`) together with
  :485 and :504-505 (a joined row is kept from one of its sentences only by the contest).
  This is gate decision 2 broken, and the plan's one accepted carry firing outside its
  condition. A 0.11-0.13 joined row (`A [@k] B [@k].`, with the period between the sentences
  dropped) is one fragment that cites the key twice. So `lengths(frags) > 1` does not mark it
  wider. The citation count marks it wider only for a sentence citing the key once. Once
  sentence A gains a second citation, only the contest stops A from taking the row, and a
  present sibling enters the contest only if it has tokens to score with. A sibling with
  none (`See [@k].`) hits the `next` and never wants the row. The code then cannot tell
  "the other sentence is deleted", which is the accepted carry, from "the other sentence is
  present but token-less".
  Reproduction (P4a): an old 0.11-0.13 row `Gravel quality declined sharply ... river [@k]
  See [@k].`, with `no` and a note. The new paragraph is `Gravel quality declined sharply
  [@k] in the lower reaches of the river [@k]. See [@k].`, so the second sentence is
  unchanged. **HEAD:** the first sentence's row takes `no` and the note. The `See` row,
  whose paraphrase is the whole paragraph, is unreviewed, and there is no warning. Controls
  on HEAD: with a long sibling (`s2`) unchanged, the row is contested and named (P4c), which
  is correct. With the first sentence edited but citing once, the row is named (P4b).
  The existing test "a sentence gaining a citation beside a short sibling takes no joined
  row's no" (test-audit.R:1794) is exactly this case. It stays green only because its short
  sibling, `short65` = `See also [@smithKey2020].`, carries one token (`also`). With
  `See [@smithKey2020].` it would fail. Round 3's `grepl` containment check made a fell-back
  sentence contest a row holding it verbatim, whatever its tokens. Round 4 replaced that
  check with the token score and so dropped the protection. The same path is open to a
  short sibling edited so that it shares no token with the row (`See also [@k]` to
  `See [@k; @j]`). Whether a sibling rewritten beyond recognition counts as "deleted"
  (P4d, which main also carries) is the owner's call. A sibling left unchanged does not.
  - **Rule:** code-check.md "A fixture that cannot reach the failure mode" ; code-check.md "A guard's scope, escape hatches, and remedies"

## The enumeration's completeness (question 2)

Each item below was reproduced unless marked as read.

- **New-row kinds it omits:**
  - (a) A target that falls back: a short sentence, or one opening with markup. This gives
    P3, and the contest gap in finding 2.
  - (b) The `gains` layout with the sibling still present. Only the `item` layouts keep a
    sibling, and there WIDE_OTHER is wider by count. This gives P4a when the sibling is
    token-less.
  - (c) A sentence merging two old sentence rows that cite the key once each (P1). HEAD
    takes the better-scoring row (`s2`'s `no`) and names the other (`yes`). This is right
    by the documented rule ("cites the key more often than the sentence"), and the `gains`
    precedent accepts it, so it is not a finding.
  - (d) Two edited sentences, each a hybrid of both old rows (P2). One takes the row it
    scores higher on, and the other ties and takes nothing; the review left is named.
    Ambiguous, so not a finding.
  - (e) A never-reviewed sentence added beside the edited one. Read only: it either contests
    the row, or is the lone neighbour that main also allows.
- **Old-row kinds it omits:**
  - FELL_OWN, a fell-back row whose short sentence is the edited one (P5a).
  - Unreviewed, notes-only and already-used rows. Read only: `free` excludes them from both
    wants, `rivals` and `top` still count them, so these paths are conservative.
- **Orders:** old-row order is covered. New-row order cannot matter, which I checked by
  reading. Wants are collected for every row before the contest, `used` is not updated
  inside the loop, and a tie takes nothing.
- **Split step and extractor:** no finding.
  - The split step fires in the steady state only when the old audit lacks a sentence's row
    (by hand).
  - A piece row and an ancestor cannot be the same row for two sentences: a line holding
    two citing sentences is in both sentences' `.wider`.
  - `.sent_frags()` start positions agree with `str_locate_all()` on non-ASCII text, in
    both a UTF-8 and a C locale.
  - Group numbers stay one per claim: `.claim_group_stable()` never reuses a taken id, even
    when several split rows share an ancestor's `.old_group`.

index, diff and changed files read from file
