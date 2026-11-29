# Findings — Backlog move 2: audit accuracy and review grouping (#59)

## Issue context

**If we do it:** an `auto` row on hard-wrapped Rmd means the passage bears on the claim, a `no_match` row says whether the abstract at least fits, and a claim with several citations is reviewed once, in a review app that reloads its CSV. **If we never do:** `auto` rows keep reading as verified when they aren't, and multi-citation claims are reviewed N times.

Planned from `planning/backlog.md`; waits on move 1, which also edits `R/audit.R`. Run `/planning-init <this issue>`: one phase per batch, one PR. If the plan finds a batch, or one of its members, is more than one PR's work, it carries the first piece and files each other piece as its own issue naming move 2.

## Batch 5: Audit match accuracy
Why here: both change what an automated verdict means, and both meet in `crd_aud_score()`. Touches: `R/rmd.R`, `R/sentence.R`, `R/audit.R`, `tests/testthat/test-rmd.R`, `tests/testthat/test-sentence.R`, `tests/testthat/test-score.R`. Gate: a new `weak` status and/or new `review_flag` values, which are stored in every audit CSV.

| issue | title |
|---|---|
| #36 | crd_cit_ext_rmd() returns the wrapped line, not the sentence |
| #9 | Abstract fallback for no_match rows after full-text search |

## Batch 6: Review app grouping
Why here: one review-app module; `claim_group` also flows through `crd_aud_write`, `crd_aud_upd` and `crd_aud_score`. Touches: `R/review.R`, `R/audit.R`, `tests/testthat/test-audit.R`. Gate: the `claim_group` column (stored in the CSV) and which of #21's tiers are in scope.

| issue | title |
|---|---|
| #21 | Group multi-citation claims for batch review |
| #18 | Reload CSV button in review app |

## Observed while planning (2026-11-28)

- `crd_aud_upd()` keeps only `manual_cols`, so `review_score` and `review_flag` are dropped on every update and must be re-scored. Pre-existing, not in scope.
- The roxygen block of `crd_aud_verify_abstract()` is split around `crd_aud_eval_inline()`'s: `man/crd_aud_eval_inline.Rd` carries verify_abstract's title. Fixed in Phase 2.
- The review app's Save writes `dat()` without `.reorder_cols()`.
- The toy DB has an abstract for `smith2020SalmonHabitat`, so the vignette's Pacific Salmon Treaty `no_match` row will get an `abstract_check`.

## Errors Encountered

| Error | Resolution |
|-------|------------|

## Phase 1: paragraph joining (#36), 2026-11-28

- `crd_sent_ext_key()` drops the period where it splits two sentences, and always has. Kept: stored
  paraphrases depend on it, and changing it would break every exact join in `crd_aud_upd()`.
- The plan proposed a bidirectional fuzzy score for the migration guard. Rejected while building:
  in the reverse direction a short old paraphrase matches any new sentence that holds its few
  words, which would carry a human `yes` to a different claim. The fallback is **containment**
  instead: an old paraphrase of 20 characters or more that appears word for word (whitespace
  collapsed, trailing period dropped) inside the new one. That is exactly how an old wrapped line
  looks inside its joined sentence. It runs only when the forward token score fails.
- The existing forward fuzzy score (0.4) already matches a sentence sharing 5 of 12 words in a
  different order, so the negative test uses a sentence sharing 3 of 12.
- A key cited in two sentences of one paragraph now gives one row with both sentences, as one line
  holding both always did; it used to give two rows when the sentences sat on different lines.

## Phase 2: abstract check (#9), 2026-11-28

- A key Zotero does not hold at all comes back from `crd_zot_abstract_lookup()` with an `NA`
  abstract, not as unresolved, so its `no_match` rows get `abstract_check = "no_abstract"`, as the
  existing message already counted such keys under "no abstract".
- A paraphrase with no tokens leaves `abstract_check` `NA` (not checked), as it leaves an `NA` row.

## Phase 3: claim_group (#21), 2026-11-28

- The stable mapping only carries a number through rows that were matched: exactly, or by the
  fuzzy fallback, whose candidates are existing rows with manual work. An unreviewed claim whose
  sentence was reworded therefore gets a new number (max + 1). Nothing else is renumbered.
- Numbers of dropped claims are never reused (new ones start above the existing maximum).
- The app's ordering and group label are pure helpers (`.review_sort()`, `.review_group_label()`
  in `R/review.R`), unit-tested in `tests/testthat/test-review.R` ahead of Phase 4's server tests.

## Phase 4: reload (#18), 2026-11-28

- shiny 1.14's `MockShinySession` accepts `showModal()` without recording it, so the server keeps a
  `pending()` reactiveVal ("reload" / "save" / NULL) that tests read; confirm and cancel are driven
  with `session$setInputs()`. `reactivePoll()` runs on the mock clock (`session$elapse()`).
- The change check compares a stamp of the file's own mtime and size, recorded at each load and
  each save, never the clock. After the app's own Save the "changed on disk" notice can linger
  until the next poll (1 s).
- Two existing defects fixed in passing, both in code this phase rewrote: the detail panel warned
  on every audit with no `paraphrase_eval` column (`row$paraphrase_eval` on a tibble), and Reload
  of a deleted file would have crashed the session.

## Plan review, 2026-11-28

The review (`planning/active/review-plan.md`) found one blocker, B1. Five findings were confirmed
by tests that failed first: B1, G1, G2, use-each-review-once, and G5.

- **B1:** the migration carried `auto` verdicts matched against fragments.
- **G1:** containment missed a wrapped line that runs on into the next sentence.
- **G2:** an unreviewed row that matched exactly also took part in the fuzzy pass and inherited a
  neighbour's `yes`. This predates the branch.

The fix replaced containment with an exact join on the paraphrase the old extractor produced,
which reproduces old output by construction.

Joining paragraphs changed `test-matching.R`: its fixture wrote two claims on consecutive lines,
which Markdown reads as one paragraph, so a key cited in both became one row. That is the
behaviour soft-wrapped Rmd always had. The fixture now separates its paragraphs.

## /code-check branch, 2026-11-28/29

- **Round 1** (3 bugs):
  - `check_no_match = FALSE` assigned into a missing column;
  - the migration used the first line's old paraphrase only;
  - mid-paragraph markers split sentences. Pandoc needs a blank line before a list, quote, heading
    or table.
- **Round 2** (2 inside round 1's fix, 1 new):
  - a verdict was carried over partly reviewed lines;
  - `claim_type`, `quote` and location came from the first row only;
  - a closing `:::` was joined into the paragraph.
- **Round 3** (1 inside round 2's fix, 1 new):
  - the agreement check read only rows that still matched exactly, so an edited line's old row,
    and its verdict, was dropped. A regression against `origin/main`.
  - a bare `>` line is a quoted-paragraph break.
- **The mechanism**, named by round 3: a many-to-one merge decided over the rows it happened to
  find, not the rows it absorbs.
- **The fix**: map each line a key sits on to its old row as the line-based update did (exact,
  else fuzzy), and carry a verdict only when every line found its row and all agree.
- **My own enumeration** of single-value picks in the touched code found one more instance:
  `.aud_scan`'s `distinct(.keep_all = TRUE)` kept one paragraph's old paraphrases for a sentence
  repeated in a section. Fixed with round 3.
- **Round 4** (2 inside round 3's fix, 1 new):
  - the migration also ran on audits 0.11.0 wrote, so every later edit cost a review. It is now
    gated on the audit having no `claim_group` column, so it runs once.
  - per-line exact-then-fuzzy let an edited line take an unchanged line's row. Now every exact
    match runs first, across all rows.
  - a joined row whose lines all failed fell back to the whole-paragraph fuzzy match and took a
    fragment's verdict. Excluded now.
- **Round 5** (1, the same mechanism): a joined row matched by the exact join skipped the line
  passes.
- **Round 6** (inside round 5's fix): the round 5 condition was too narrow. Now every joined row is
  decided over everything it absorbs: its exact match plus each line's old row. It counts as
  covered when the sentence matched whole or every line found its row.
- **Round 7** (inside round 6's fix): with the seed gone, a line whose exact row was taken went to
  the fuzzy pass and took a neighbouring claim's row. The general rule now matches the line-based
  update: a line with an exact old row never fuzzy-matches.
- **Harnesses** (scratch, kept for the record of method, not committed): 25 scenarios from
  round 4, 5 from round 6 and 34 from round 7, each run on `origin/main` and on the branch.
  - At each fix, only the targeted scenarios changed, and always in the safe direction.
  - The property checked: a protected verdict is carried onto one row whose absorbed rows all
    agree, or its row is left unreviewed with a warning, or it is dropped where `origin/main`
    drops it.
- **Round 8** (2, in the migration's fuzzy pass): a line whose best match was the row's own took the
  next-best row of another claim, and a migrating line beat a one-line row for an old row. Cut back:
  the migration now matches lines by exact text only. A line edited since matches nothing, so its
  claim comes back unreviewed and a warning names every review the update could not place. A
  verdict is decided over every old row holding one of the row's texts, whoever took it.
- **Round 9** (1, a new place): the paragraph-level fuzzy fallback for one-line rows, made
  "each old row once" by the plan review, served rows in document order and fell through to
  next-best rows, moving reviews between claims. Rewritten: each row's best over all old rows, or
  nothing.
- **Round 10** (inside round 9's fix): ranking proposers by score let a short sentence beat the
  edited owner (each score is a row's own token share), and unreviewed rows were never scored.
  Contested rows now go to nobody, with a warning naming them, and every old row is scored.
- **Round 11** (inside round 10's fix): two silent losses. A review whose best-matching sentence
  took nothing went unnamed outside migrate mode, and notes on a contested `auto` row were never
  named. The "not carried" warning now runs in every mode, for every review an edited sentence
  resembled, and both warnings name notes as well as verdicts.
- **Round 12** (enumeration): 197 old rows holding a person's work traced to their end states;
  every one was carried, absorbed into a warned row, named as contested, named as not carried, or
  dropped only where its sentence is gone. One fragile finding: a `notes` column deleted by hand
  silenced the warnings. Missing manual columns are now read as empty.
