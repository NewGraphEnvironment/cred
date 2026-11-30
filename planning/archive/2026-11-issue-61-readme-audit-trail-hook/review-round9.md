## Checklist read

- `git show HEAD -- vignettes/audit-trail.Rmd` (the one-sentence cut, line 161).
- `vignettes/audit-trail.Rmd` lines 100-191: the sections before it (reviews committed one per commit), "When an update cannot carry a review", and the hook section after it.
- `R/audit.R` roxygen for `crd_aud_upd()` (lines ~114-188): the warning rules (a review no row takes is named when an edited sentence resembled it, or when its row held more than one claim and its key is still cited; one whose sentence is gone is dropped silently; on the split and line-upgrade paths an uncarried human verdict leaves the row unreviewed with a warning naming it).
- Rule: writing.md "State each claim by the code's definition".

## Clean

No issues found.

- "A review it cannot carry is left behind": true on every path the roxygen describes. An uncarried review does not reach the updated audit, whether its row is gone or (split and line-upgrade cases) the row stays unreviewed. Since the cut, the sentence no longer says the row comes back, which was false for a deleted sentence.
- "its warnings name reviews to redo, by the rule `?crd_aud_upd` states": it does not say every uncarried review is named. It points to the help, which names only some of them (a review whose sentence is gone is dropped without a warning). That matches the code.
- Next paragraph, "The commit before the update still holds every one of those reviews": "those reviews" now refers to the reviews the update cannot carry. Every such review was in the CSV before the update, so the commit before the update holds it. This rests on the vignette's workflow of committing each review (lines 100-104, and line 169's own commit), and the cut did not change that. The paragraph still reads true.
