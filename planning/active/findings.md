# Findings — Backlog move 4: README, audit-trail vignette and pre-commit hook (#34, #17, #3) (#61)

## Issue context

**If we do it:** the README describes corpus search as well as the audit, the package is described by what it checks rather than by bookdown and `@citekey`, the audit-trail workflow is documented, and report repos can block commits that carry `no_match` rows. **If we never do:** the README undersells the package's larger half, and unsupported claims can still be committed unnoticed.

Planned from `planning/backlog.md`; waits on moves 2 and 3, whose app and status changes these documents describe and this hook relies on, and on move 5, whose PR also edits `vignettes/citation-audit.Rmd`. Run `/planning-init <this issue>`: one phase per batch, one PR. If the plan finds a batch, or one of its members, is more than one PR's work, it carries the first piece and files each other piece as its own issue naming move 4.

## Batch 9: Docs
Why here: one pkgdown build and one review copy of the pages, and #71 rewrites the README opening #34 also rewrites. Touches: `README.Rmd`, `README.md`, `DESCRIPTION`, `vignettes/citation-audit.Rmd`, a new `vignettes/audit-trail.Rmd`. Gate: none.

| issue | title |
|---|---|
| #34 | README: add corpus search; drop shipped roadmap item |
| #17 | Add audit trail vignette |
| #71 | Describe cred by what it checks, not by bookdown and @citekey |

## Batch 10: Pre-commit hook
Why here: it blocks on the statuses batch 5 may redefine. Touches: `inst/hooks/`, `R/hook.R`, `tests/testthat/test-hook.R`. Gate: the default audit CSV path, and blocking only on newly staged `no_match` rows.

| issue | title |
|---|---|
| #3 | Add git pre-commit hook for citation audit (crd_hook_install) |
