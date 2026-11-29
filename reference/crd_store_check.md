# Check each stored document against the Zotero item it came from

A store records, for each document, the Zotero item it belongs to: the
parent item's key and library, the attachment, and the item's version
and modification time when the document was read
([`crd_store_build()`](https://newgraphenvironment.github.io/cred/reference/crd_store_build.md)
and
[`crd_store_update()`](https://newgraphenvironment.github.io/cred/reference/crd_store_update.md)
write the record). This compares that record with Zotero as it is now,
so a document whose item has gone, or changed since, is found rather
than quietly joining nothing.

## Usage

``` r
crd_store_check(store, zotero_dir = "~/Zotero")
```

## Arguments

- store:

  a store: the path to a `.duckdb` file, or a store from
  [`crd_store_connect()`](https://newgraphenvironment.github.io/cred/reference/crd_store_connect.md).

- zotero_dir:

  `character(1)` path to the Zotero data directory. Default
  `"~/Zotero"`.

## Value

A [tibble](https://tibble.tidyverse.org/reference/tibble.html), one row
per document and item (a file that sits under two items has two), in
`origin` order:

- `origin` (`character`) — the document's origin in the store.

- `citation_key` (`character`) — the item's citation key now, `NA` where
  the item has none or is not found.

- `item_key`, `library`, `attachment_key` (`character`) — as recorded.
  `library` is `"user"` for My Library, or a group's groupID.

- `item_version`, `item_version_now` (`integer`) — Zotero's sync version
  of the item when the document was read, and now.

- `item_modified`, `item_modified_now` (`character`) — its modification
  time (UTC) then and now. This moves with an edit not yet synced, which
  the version does not.

- `status` (`character`):

  - `"ok"` — the item is live and unchanged.

  - `"changed"` — the item's version or modification time has moved: the
    item was edited since the document was read.

  - `"attachment_gone"` — the item is live, but the attachment the
    document was read from is no longer one of its live attachments:
    trashed, deleted, or moved to another item. A PDF replaced in Zotero
    reads this way, since the replacement is a new attachment.

  - `"trashed"` — the item is in the trash. Zotero moves the items
    merged into another to the trash.

  - `"missing"` — no item with that key in that library: deleted, or its
    trash emptied.

  - `"no_library"` — the recorded library is not in this Zotero (a group
    library this machine does not sync), so the item cannot be checked
    here.

  - `"not_recorded"` — the store has no record for the document (built
    before records existed); rebuild it to record one.

## Details

The store is opened read-only, and Zotero's database is read as
[`crd_zot_src_lookup()`](https://newgraphenvironment.github.io/cred/reference/crd_zot_src_lookup.md)
reads it. Only DBI and duckdb are needed, not ragnar or Ollama.

## See also

[`crd_store_update()`](https://newgraphenvironment.github.io/cred/reference/crd_store_update.md)
to bring a store up to date with Zotero.

## Examples

``` r
if (FALSE) { # \dontrun{
chk <- crd_store_check("data/rag/vca_refs.duckdb")
chk[chk$status != "ok", c("origin", "citation_key", "status")]
} # }
```
