# Code-check round 1, branch 77-backlog-move-7 against origin/main

## Checklist read

- code-check.md: by heading. Read the prose (table rows skipped) of all 14 H3s under `## Mechanisms`. Of `## Rules that stand alone`, `## Security` and `## Spreadsheets and PDFs`, read none in full (headings and first sentences from the index only; none names a tool or shape this diff uses).
- code-check-r.md: by heading. Read "Cross-function consistency for label/string normalization", "Tests that silently do not run", "`system2(stdout = TRUE)` warns on a non-zero exit instead of raising, so a `tryCatch(error =)` around it never fires", "A `data-raw/` script must load the source tree, not the installed package". The rest (about 130 headings) were not read past the index.
- code-check-shell.md: by heading. None read past the index: the diff has no shell code.
- code-check-spatial.md: by heading. None read past the index: the diff has no spatial code.

Index, diff and changed files read from file.

## Findings

- **[severity: bug]** R/rmd.R:204-207 (`.para_keys()`) — In a `.qmd`, the cross-reference skip matches the type case-sensitively (`grepl(xref, keys)`), but Quarto folds case. Quarto 1.4.553, the version the branch's type list comes from, does this in `share/filters/main.lua`. `refType()` (line 2843) returns `pandoc.text.lower(match)`. `resolveRefs()` (lines 12072-12079) treats any id whose lower-cased type is valid as a cross-reference: it sets `upper` when the id starts with a capital, lower-cases the label's first character for the lookup, and an unresolved valid type gives `?@label` and a warning (line 12180), never a citation. So `@Fig-temp` and `@Sec-habitat` are Quarto cross-references. Quarto documents the capitalised form for a reference that opens a sentence (it prints "Figure 1"). The audit reads both as citation keys: on a scratch `0100-a.qmd` holding `As @Fig-temp shows and @Sec-habitat says, fish move [@doe2021NoFile].`, `.cit_keys_file()` returns `"Fig-temp" "Sec-habitat" "doe2021NoFile"`. That is the defect #73 fixes (false rows, a cross-reference in a real citation's claim group), surviving for the capitalised spelling, and it is common because it is how a sentence starts. It also makes the new public text wrong: NEWS ("a cross-reference such as `@sec-habitat` or `@fig-temp` (any of Quarto's 21 types) is not read as a citation"), README, the vignette, `?crd_cit_ext_rmd` and the research note. Every test fixture uses lower-case types, so the suite cannot reach this. Fix: `grepl(xref, keys, ignore.case = TRUE)`, plus a fixture with `@Fig-x` and `@Sec-x`. The `.Rmd` path and the "a key that merely starts like a prefix" cases are unaffected, because the pattern still needs the `-` right after the type.
  - **Rule:** code-check.md "A guard's scope, escape hatches, and remedies" ; code-check.md "A fixture that cannot reach the failure mode"

Checked and not flagged:
- `.rmd_paragraphs()`'s split trim (left, quote marker, then right) gives the same `text` as before for indented, quoted, lazy-continuation and tab-indented lines, so no existing row's paraphrase moves.
- `.in_comment()`'s position mapping is right with non-ASCII text before a comment, on a tab-indented line, and on a lazy blockquote continuation. Probed against pandoc 3.9 on scratch files, it agreed on every case.
- A latin-1 byte in a chapter errors on both origin/main and the branch, in `crd_chnk_strip()`, before any new code runs. This is not a regression.
- `still_cited` in `crd_aud_upd()` reads the new extraction (`merged`), so a commented key does not keep a stale "review again" warning alive.
- `jsonlite`, which the oracle test uses, is in Imports. `pkgload` appears only in `data-raw/`.
- Public text: the research note, NEWS, README and planning files describe the reports in aggregate only. I found no host, local path or client name. The planning files name the private conventions repo only by its bare name, as earlier archives and the synced CLAUDE.md already do.
