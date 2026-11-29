# Take a consistent copy of a live Zotero database

Zotero 10 keeps `zotero.sqlite` in write-ahead-log (WAL) mode: a commit
goes to `zotero.sqlite-wal` and reaches the main file only when Zotero
checkpoints it, which it does when it closes. A reader that opens the
main file alone, as an `immutable` read does, sees the library as it was
at the last checkpoint, without saying so: items and attachments a sync
has just brought in are not there.

## Usage

``` r
crd_zot_snapshot(
  zotero_dir = "~/Zotero",
  dest = tempfile(.crd_zot_snapshot_prefix),
  tries = 3L
)
```

## Arguments

- zotero_dir:

  `character(1)` path to the Zotero data directory. Default
  `"~/Zotero"`.

- dest:

  `character(1)` a directory, which must not exist yet, to write the
  copy into. Default a new temporary directory.

- tries:

  `integer(1)` copies to attempt before giving up while Zotero keeps
  writing. Default `3L`.

## Value

`character(1)` the path of the copied `zotero.sqlite`. Remove
[`dirname()`](https://rdrr.io/r/base/basename.html) of it when done.
Stops with a `cred_zot_snapshot_unstable` error when the database
changed during every attempt, and with a `cred_zot_snapshot_copy` error
when the copy itself failed (a full disk, a file it cannot read).

## Details

`crd_zot_snapshot()` copies the database and its log together, keeps the
pair only when neither file changed while it was copied (Zotero writing
mid-copy would leave a log that does not match its database), and then
folds the log into the copy, so what it returns is one ordinary database
file holding every committed change. Zotero is never locked: only the
copy is opened.

cred's own Zotero reads
([`crd_zot_src_lookup()`](https://newgraphenvironment.github.io/cred/reference/crd_zot_src_lookup.md),
[`crd_zot_abstract_lookup()`](https://newgraphenvironment.github.io/cred/reference/crd_zot_abstract_lookup.md),
[`crd_store_build()`](https://newgraphenvironment.github.io/cred/reference/crd_store_build.md),
[`crd_store_update()`](https://newgraphenvironment.github.io/cred/reference/crd_store_update.md),
[`crd_store_check()`](https://newgraphenvironment.github.io/cred/reference/crd_store_check.md)
and the citation keys
[`crd_search()`](https://newgraphenvironment.github.io/cred/reference/crd_search.md)
names) take a snapshot like this whenever a log with commits in it sits
beside the database. Call it yourself to read Zotero from your own code.

## Examples

``` r
toy <- system.file("extdata", package = "cred")
snap <- crd_zot_snapshot(toy)
con <- RSQLite::dbConnect(RSQLite::SQLite(), snap)
RSQLite::dbGetQuery(con, "SELECT count(*) AS items FROM items")
#>   items
#> 1     5
RSQLite::dbDisconnect(con)
unlink(dirname(snap), recursive = TRUE)
```
