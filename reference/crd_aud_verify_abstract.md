# Check audit rows against their Zotero abstracts

For rows where `verified` is `NA` (no source file attached in Zotero),
queries the local Zotero database for the abstract of each cited item
and scores it against the `paraphrase` using token overlap. Rows that
score at or above `min_score` receive `verified = "abstract_match"` and
the abstract text as their `quote`.

## Usage

``` r
crd_aud_verify_abstract(
  audit_file,
  zotero_dir = "~/Zotero",
  min_score = 0.2,
  overwrite_verified = FALSE,
  library = getOption("cred.zotero_library"),
  check_no_match = TRUE
)
```

## Arguments

- audit_file:

  `character(1)` path to the audit CSV.

- zotero_dir:

  `character(1)` path to the Zotero data directory. Default
  `"~/Zotero"`.

- min_score:

  `numeric(1)` token overlap threshold. Default `0.2`.

- overwrite_verified:

  `logical(1)` if `TRUE`, reprocess existing `"abstract_match"` rows and
  re-check `no_match` rows that already have an `abstract_check`. Never
  overwrites human-reviewed rows (`yes`, `no`, `corrected`, `context`).
  Default `FALSE`.

- library:

  The Zotero library citation keys resolve in, passed to
  [`crd_zot_abstract_lookup()`](https://newgraphenvironment.github.io/cred/reference/crd_zot_abstract_lookup.md);
  see
  [`crd_zot_src_lookup()`](https://newgraphenvironment.github.io/cred/reference/crd_zot_src_lookup.md).
  A key found in more than one library is warned about and left `NA`.
  Default `getOption("cred.zotero_library")`.

- check_no_match:

  `logical(1)` if `TRUE` (default), also check `no_match` rows and write
  `abstract_check`. `FALSE` touches `NA` rows only, as before cred
  0.11.0.

## Value

The updated audit data frame, invisibly. Writes to `audit_file`.

## Details

Rows where `verified` is `"no_match"` (a source file was searched and no
passage scored above threshold) are checked against the abstract too,
but keep their verdict: the result goes in an `abstract_check` column,
`"ok"` when the abstract scores at or above `min_score`, `"fail"` when
it does not, and `"no_abstract"` when Zotero holds none. `NA` means not
checked (including a key left unresolved).
[`crd_aud_score()`](https://newgraphenvironment.github.io/cred/reference/crd_aud_score.md)
scores a `no_match` row whose abstract fits as less suspect than one
whose abstract does not. The column means something only on a `no_match`
row; scoring ignores it elsewhere. Each row this function changes has
its `review_score` and `review_flag` cleared, so the next
[`crd_aud_score()`](https://newgraphenvironment.github.io/cred/reference/crd_aud_score.md)
scores it afresh.

Abstract matching confirms the citation is plausibly in the right domain
but cannot verify a specific quote from the body of the paper. A hit
means the cited source covers the general topic of the claim; a miss
does not mean the citation is wrong — the claim may simply not appear in
the abstract.

## Examples

``` r
if (FALSE) { # \dontrun{
crd_aud_verify_abstract("background/citation_audit.csv")
} # }
```
