# Plan review for #59 (Plan agent, background, spawned 2026-11-28T23:35:46Z)

The review read the plan against the code at the baseline and the working tree mid-Phase 1.
Each finding is listed with the verdict reached after probing it. Fixes land in the commit
that carries this file, or in Phase 5 where they are docs.

## Blocker

- **B1. A migrated row carries the fragment's machine verdict.** The containment match copied
  `verified = "auto"`, `quote` and `candidate_quotes` found from a line fragment, and
  `crd_aud_verify_all()` skips rows with a machine status, so the bad matches survive the upgrade.
  CONFIRMED by test. Fixed: a migrated row carries a human verdict, its quote and location, its
  notes and its claim number; a machine verdict and its quote are cleared, so `verify_all` matches
  the whole sentence.

## Gaps

- **G1. Containment misses a line that runs on into the next sentence.** The old full-line
  fallback includes the next sentence's start, which is not inside the new sentence. CONFIRMED by
  test. Fixed by the reviewer's deterministic route: extraction also computes the paraphrase the
  old line-by-line code produced (`crd_sent_ext_key()` of the key's line), and `crd_aud_upd()`
  exact-joins on it. Containment is removed.
- **G2. An exact-matched unreviewed row steals a neighbour's review.** The fuzzy pass took every
  row with no manual work, exact matches included, and reused existing rows. CONFIRMED by test
  (summer/winter sentences under one key). Fixed: exact matches are excluded, and each existing
  row is used at most once.
- **G3. Plan text: a heading or table row must end its block; a quoted paragraph splits per line.**
  Plan text updated. Blockquote lines now join with their `>` stripped.
- **G4. claim_group mapping under-specified.** Already built as asked (own join, `as.integer`,
  first-appearance order, most-carried then smaller id, max over the old CSV). Added a merge test
  and ids of 10 or more. NA paraphrases in a hand-edited CSV: noted, not handled.
- **G5. A stale score after `verify_abstract`.** CONFIRMED (also already true for NA rows that
  become `abstract_match`). Fixed: `verify_abstract` clears `review_score` and `review_flag` on
  each row it changes.
- **G6. test-zotero pins verify_abstract's message.** Probed: still passes (81 of 81). Empty-token
  rows stay `NA`, as built.
- **G7. Sort in `filtered()`, not the table.** Already so.
- **G8 / AC1. The default `auto` filter hides a group's other rows; #21's Tier 2 asks for the claim
  with its sources side by side.** Accepted: the detail panel lists every row of the group (key,
  verdict, score, quote) from the full audit, whatever the filter.
- **G9. Save over a changed file has no lossless choice.** Accepted as a follow-up issue (reload
  and re-apply edits), not built here.
- **G10. Docs.** Taken into Phase 5: score meanings (already done in Phase 2), the vignette's three
  "remaining NA rows" lines and its `crd_aud_upd` section, `CLAUDE.md`, the wrong "retained but
  flagged" in `crd_aud_upd`'s help, and a development heading in `NEWS.md`.
- **G11. Tests.** Added: wrapped and one-line-per-paragraph chapters give the same audit; a key in
  two sentences of one paragraph; a two-line blockquote.
- **G12. YAML front matter joins into one paragraph.** Fixed: a leading YAML block is blanked.
  Multi-line HTML comments: noted, not handled.

## Ordering

- **O1. Review-app work before it is testable.** Met another way: the ordering and label logic
  became pure helpers tested in Phase 3, and the server tests followed in Phase 4.
- **O2. A Phase 2 column dropped by an app save.** One PR, as planned.

## Assumptions

- **A1. testServer specifics.** All as built (pending reactiveVal, inputs set, `session$elapse`).
- **A2. File state, not the clock.** As built; a deleted file is handled on Reload.
- **A3. One claim can split into two groups** when a key is cited in two sentences of one
  paragraph. Accepted and documented.
- **A4. Fallback is the whole paragraph** on a short or lowercase-start fragment. Accepted (the
  same as soft-wrapped Rmd today) and documented.
- **A5. `abstract_check` is meaningful only on `no_match` rows.** Documented.
- **A6. The vignette's Treaty row fails the abstract check.** Agreed.

## Scope

- **S1. Show `abstract_check` in the app.** Done: shown beside a `no_match` row's quote.
- **S2. `abstract_match` missing from the edit dropdown,** so editing notes on such a row silently
  sets it to `auto`. One-line fix, made.
- **S3.** Agreed.

## Acceptance

- **AC2. #36 proof automatic.** The wrapped-equals-unwrapped test (G11) and B1's test.
