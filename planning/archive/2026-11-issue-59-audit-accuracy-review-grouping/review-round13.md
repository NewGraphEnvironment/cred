## Checklist read

Read in full: code-check.md "Zero-length, empty, and unset are three different things" and
"Written data outlives the fix"; code-check-r.md "`$` on a list partial-matches, so a longer
sibling key answers for a missing one" and "`ifelse()` with an all-NA test returns a logical
vector, whatever `yes` and `no` are". The rest of the 38 code-check.md and 134 code-check-r.md
headings were not read in full (index only). Index, diff and changed files read from file.

## Clean

Scope: commit 6e29002 (the round-12 fix), R/audit.R crd_aud_upd() lines 185-188, and its test.

Checked, each by reading the code and, where marked, by running HEAD and 8dd15d8 side by side
in detached worktrees (since removed):

- Test suite: `testthat::test_file("tests/testthat/test-audit.R")` after `load_all()` at HEAD,
  0 failed, 0 errors, 0 skipped.
- Output column set and order (run): an audit with no `abstract_check` and no
  `candidate_quotes` writes a byte-identical CSV before and after
  (`section,claim_group,citation_key,verified,notes,abstract_check,claim_type,paraphrase,quote,page_or_section,candidate_quotes,row_id`).
  The fix cannot change the column set: before it, `merged` already gained every missing
  manual column as `NA_character_` after the join, and `.reorder_cols()` fixes the order,
  every manual column being in `.audit_col_order`.
- `has_manual`, `person`, `migrate`: `migrate` is computed before the new loop, from
  `claim_group`, which is not a manual column. Where every manual column already exists, the
  loop adds nothing, so `has_manual` and `person` are unchanged. Where one was missing, they were
  `logical(0)` before (tibble `$` gives NULL, never a partial match). That error was worse than
  silent warnings: at 8dd15d8 an audit with no `notes`, no `verified`, or no
  `notes`/`quote` stopped with "missing value where TRUE/FALSE needed" in the fuzzy path, and
  the CSV was not updated (run). At HEAD each case completes with a correct CSV.
- Gated branches now always taken (`"notes"`, `"claim_type"`, `"candidate_quotes"` `%in%
  names(e)`): each then assigns NA (`.join_distinct()` of all-NA is `NA_character_`; an empty
  `ct` yields `NA_character_`), which is what the row already held. A legacy wrapped audit
  with no notes/quote/page columns gives an identical CSV before and after (run).
- Types: the added columns are character. A column read as logical (all NA) is untouched by
  the fix and is coerced to character on its first character assignment, as before. A
  zero-row audit adds `character(0)` columns without error, with identical output (run).
