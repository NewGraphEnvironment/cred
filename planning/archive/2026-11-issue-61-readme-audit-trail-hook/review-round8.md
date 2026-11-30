## Checklist read

Diff read from file (`diff8`). Code read: the `crd_aud_upd()` roxygen in R/audit.R (lines 116-190), the split warning (~317), the pre-0.11.0 conflict warning (~520), the contested and `lost` warnings (~533-540) with `still_cited`/`reached` (451-475); `crd_aud_pre_commit` staging logic in R/hook.R (209-235); vignettes/audit-trail.Rmd 155-185.

Checks against the code:

- "its warnings name reviews to redo, by the rule `?crd_aud_upd` states": holds. The roxygen states the rule. The main paragraph says a review is named when an edited sentence resembled it, or when its row held more than one claim and its key is still cited; one whose sentence is gone is dropped. The pre-0.14.0 paragraph covers the split case, the pre-0.11.0 paragraph says every unplaced review is named, and `@param min_similarity` covers contested rows. These match the `lost` condition `migrate | reached | (!single & still_cited)` plus the separate `contested` and `split_named` warnings.
- "The commit before the update holds every review the audit had" (vignette 163, 169): holds on the workflow the paragraph prescribes (the audit committed, then the update in a commit of its own). On the hook path, the hook updates only when the working copy matches the staged copy, and it leaves the result unstaged. So the commit that runs it records the CSV as it was before the update, and `HEAD:` then holds it.
- README "A review it cannot carry is left behind": holds.

## Findings
- **[severity: fragile]** vignettes/audit-trail.Rmd:161 — "A review it cannot carry is left behind: the row comes back unreviewed". This covers a review whose sentence was deleted, which is the case `?crd_aud_upd` calls "simply gone ... dropped". That review has no row in the updated audit, so no row comes back unreviewed. It is also never named: `lost` requires `reached` or a still-cited multi-claim row, and a deleted single-claim sentence is neither. The commit removed the earlier explicit "dropped without a warning" clause, so the sentence now gives every unplaced review a row to come back as, which the code does not do. The reference to `?crd_aud_upd`'s rule covers the warnings half, but not the "row comes back" half. Suggested wording: "the row, if its sentence is still there, comes back unreviewed". Or keep the dropped case explicit.
  - **Rule:** writing.md "State each claim by the code's definition"
