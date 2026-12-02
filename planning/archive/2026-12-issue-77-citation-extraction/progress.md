# Progress — Backlog move 7: citation extraction and store connect doc (#77)

## Session 2026-12-01

- Plan-mode exploration — phases approved by user (owner answered the extraction and Quarto forks)
- Created branch `77-backlog-move-7-citation-extraction-and-s` off origin/main
- Scaffolded PWF baseline from issue #77 with approved phases
- Next: start Phase 1

## Phase 1, 2026-12-02

- Completed: batch 13 member re-check (FREE #72, #73); HTML comment mask in `.cit_ext_rmd()`
  through `.cit_read()` / `.para_keys()`; comment tests, the pandoc-oracle test and the
  `crd_aud_upd()` review test; `data-raw/citation_compare-pandoc.R` (0 disagreements on five
  reports); `research/citation-extraction.md`. Plan review folded in (`review-plan.md`).
- Next: Phase 2, Quarto

## Phase 2, 2026-12-02

- Completed: Quarto cross-reference skip in `.qmd` (any case) from Quarto 1.4.553's
  `valid_ref_types()`, 21 types (the plan's list had `alg` and lacked `prf`; measured list
  used); `.chapter_order()` / `.section_name()` read `.qmd`; tests in test-rmd.R and an
  end-to-end `crd_aud_write()` on two `.qmd` chapters; mutation: 9 failures without the fixes.
- Next: Phase 3, store connect doc

## Phase 3, 2026-12-02

- Completed: batch 14 re-check (FREE #74); `?crd_store_connect` points to `crd_store_push()`;
  grep found no other copy (two NEWS.md hits are a historical entry on another subject).
- Next: Phase 4, docs and release prep

## Phase 4, 2026-12-02

- Completed: README and vignette describe Quarto support and the comment rule (no research path
  in public text); `pattern` docs for `crd_aud_write()`, `crd_aud_upd()`, `crd_hook_install()`;
  NEWS under the development heading (with the update-first advice and the `.qmd` section
  caveat from the plan review); CLAUDE.md architecture line and a design bullet.
- Next: validation (`devtools::check()`, `/code-check branch`)

## Validation and code-check, 2026-12-02

- `/code-check branch`: 8 rounds, ended by enumeration (`review-verdict.md`,
  `review-enumeration.md`). Round 1: Quarto's type is case-insensitive. Round 2: an escaped
  `<!--` and one in unblanked code. Round 3: comments crossing list/quote/table/footnote
  boundaries. Round 4: round 3's container-mirroring fix misread blocks both ways. Round 5:
  the block-comment rule masked across lines inside literal blocks, and `<!-->`. Round 6:
  `--!>` / `-- >` rejection, unrecorded one-line silent contexts. Round 7: form feed,
  fixtures, prose. Round 8: prose only. The design moved from "mask pandoc's comments" to
  "hide a key only in a one-line comment, read the rest" (fail loud).
- Five-report comparison after each change: 774 vs 774.
- Next: `devtools::check()`, `/planning-archive`, `/gh-pr-push`
