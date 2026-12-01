# Launch an interactive review app for the citation audit CSV

Opens a local Shiny app in your browser. Click any row to see the full
`paraphrase` and `quote` side by side, set `verified` from a dropdown,
add `notes`, and save changes back to the CSV. The CSV remains the
source of truth — git history is preserved.

## Usage

``` r
crd_aud_review(audit_file, launch_browser = TRUE)
```

## Arguments

- audit_file:

  `character(1)` path to the audit CSV produced by
  [`crd_aud_write()`](https://newgraphenvironment.github.io/cred/reference/crd_aud_write.md).

- launch_browser:

  `logical(1)` open the app in the system browser. Default `TRUE`.

## Value

Called for side effects. Writes to `audit_file` on Save.

## Workflow

1.  Filter to `"auto"` rows (default on open). Rows that share one claim
    (`claim_group`, see
    [`crd_aud_write()`](https://newgraphenvironment.github.io/cred/reference/crd_aud_write.md))
    sit together, in document order, and the detail panel lists every
    source the claim cites, with its verdict and quote, whatever the
    filter hides.

2.  Click a row — full paraphrase and quote appear below.

3.  Read both, set `verified` to `yes` / `no` / `corrected` / `context`.

4.  Add a `notes` entry if the claim needs correction or explanation.

5.  Click **Update row** to apply, then **Save to CSV** when done.

## By claim

The **By claim** switch in the top bar lists one row per claim instead:
its `claim_group`, how many sources it cites, its group flag (see
[`crd_aud_score()`](https://newgraphenvironment.github.io/cred/reference/crd_aud_score.md),
read from the verdicts as they stand now) and its text. A claim is
listed when any of its rows passes the filters. Click one to see a card
per source beside it: verdict, score, page, top quote, the other
candidate passages folded away, and its own `verified` and `notes`.
**Mark all** sets one verdict on every source of the claim, those the
filters hide included, and applies the notes typed on the cards;
**Update claim** applies each card's own values. Apply what you type
before switching views: an edit in one view redraws the other from the
data, and text typed there and not applied is lost. The **Claim** filter
shows one claim alone in either view. When the CSV has a `group_flag`
column, Save writes it afresh from the saved verdicts.

The app notices when another session rewrites the CSV (for example
[`crd_aud_verify_all()`](https://newgraphenvironment.github.io/cred/reference/crd_aud_verify_all.md)
or
[`crd_aud_score()`](https://newgraphenvironment.github.io/cred/reference/crd_aud_score.md)
run in a terminal) and says so in the top bar. **Reload CSV** reads it
again, asking first if you have unsaved edits, and **Save to CSV** asks
before overwriting a file that changed since it was loaded.

Both questions offer **Reload and re-apply my edits**: the file is read
again and each unsaved edit (a `verified` or `notes` you changed) is put
back on its row, found by section, citation key and sentence, since
[`crd_aud_upd()`](https://newgraphenvironment.github.io/cred/reference/crd_aud_upd.md)
renumbers `row_id`. An edit goes back where the cell still holds what
you changed, and a human verdict also goes over a machine one (`auto`,
`abstract_match`, `no_match`, `NA`) that another run wrote. The file's
value is kept, and the edit listed, when the row is gone or appears
twice, when someone else changed the cell since, or, for a verdict, when
the row now quotes another passage than the one you read. The edits that
went back are still unsaved: Save writes them with the other session's
changes.

## Examples

``` r
if (FALSE) { # \dontrun{
crd_aud_review("background/citation_audit.csv")
} # }
```
