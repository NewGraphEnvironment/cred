# Code-check round 1, branch 67-backlog-move-5-sentence-rows-and-grouped (base origin/main a079673)

## Checklist read

- **code-check.md** (38 H3): read the prose of all 14 under `## Mechanisms` (tables skipped). Not
  read: the 24 under Rules that stand alone, Security, and Spreadsheets and PDFs (no tool or shape
  of theirs in this diff).
- **code-check-r.md** (134 H3): read 17: "Read-back shape must match write-back shape";
  "Cross-function consistency for label/string normalization"; "`$` on a list partial-matches, so
  a longer sibling key answers for a missing one"; "`nzchar(NA)` is TRUE — non-empty checks
  silently pass NA"; "`paste()` with a zero-length argument returns length ONE, not zero";
  "`strsplit()` drops a trailing empty field, so a trailing separator vanishes"; "CSV whitespace:
  `trim_ws` and `strip.white` do not do what the name suggests"; "`vapply(..., USE.NAMES = FALSE)`
  strips ALL dimnames, row names included"; "`match()` treats NA as a matchable VALUE, so two
  unknowns join to each other"; "`unlist()` prefixes a `split()` group's name, so reassembling by
  name silently yields all-NA"; "`[[` on a named ATOMIC vector with an absent key is an error, not
  `NULL`"; "`data.frame()` recycles a scalar against a zero-length column"; "A dot-prefixed column
  name can be swallowed by the verb's own formal"; "`\<` and `\>` are word boundaries in R's
  default regex, not escaped `<` and `>`"; "Inside a dplyr verb, a column named like a local
  variable wins"; "`ifelse()` with an all-NA test returns a logical vector, whatever `yes` and
  `no` are"; "`sub()` takes one replacement, not one per element". Not read: 117.
- **code-check-shell.md** (75 H3): read 0 (the diff has no shell). Not read: 75.
- **code-check-spatial.md** (99 H3): read 0 (no spatial code). Not read: 99.

## Findings

- **[severity: fragile]** R/audit.R:444-459 (fuzzy pass, `best <- cand[which.max(scores)]`) —
  in a steady-state audit written by this branch, a sentence that falls back to its paragraph
  (any bulleted list item's first sentence, since the paragraph text keeps its `- ` / `* `
  marker; or a first sentence under 40 characters) gives a row whose paraphrase is the whole
  paragraph, a strict superset of every sibling sentence citing the same key. `.token_score()` is
  the share of the edited sentence's tokens found in the old text, so for any edit to a sibling
  sentence B the old paragraph row scores at least as high as B's own old row, and wins outright
  or on the tie (`which.max` takes the earlier row, which it is whenever the fell-back sentence
  comes first). B' then wants the paragraph row; it is blocked by the `.n_cite` guard and
  contested with the fell-back row, which also wants it; B's own old row is wanted by nobody. So
  a one-word edit to B leaves B's review uncarried (named in the "not carried" warning) where its
  own row was the obvious match, and the paragraph row's review is named as contested. Nothing
  is lost silently, but the edited sentence's review is never carried in this configuration, on
  every update, not only the first one. This is not among the costs the plan accepts: those
  cover the fell-back row's own review when its paragraph changes, and edits made before the
  first update. On `main` the same paragraph was one row, and an edit carried its review by the
  fuzzy match. Reproduced on a copy of HEAD: Rmd
  `- Dams raise water tables in summer [@kkkk1111]. Beaver ponds store sediment from upstream reaches for decades [@kkkk1111].`,
  `crd_aud_write()`, verdicts `no` (paragraph row) and `yes` (sentence B row), then `sediment` ->
  `fine sediment` in B and `crd_aud_upd()`: both rows come back unreviewed, with warnings
  "matched by more than one edited sentence ... (no)" and "not carried to any row ... (yes)".
  One possible remedy: when choosing `best`, leave out candidates that are blocked for this row
  (or rows that fell back, whose text holds other sentences), so the sentence's own old row can
  win. Check the result against the contest rule.
  - **Rule:** code-check.md "A proxy is not the property"

index, diff and changed files read from file
