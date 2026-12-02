# Changelog

## cred (development version)

- The audit no longer reads a citation inside an HTML comment that opens
  and closes on one line (`<!-- ... -->`); a comment over several lines
  is still read, since whether pandoc hides it depends on the block it
  sits in. Measured on 106 real chapter files, such comments were the
  only place the audit’s citation keys and pandoc’s differed; a few
  rarer forms still differ, such as an email address in prose, none of
  them found in those chapters
  ([\#72](https://github.com/NewGraphEnvironment/cred/issues/72)). A
  citation commented out on one line leaves the audit at the next
  [`crd_aud_upd()`](https://newgraphenvironment.github.io/cred/reference/crd_aud_upd.md);
  run it before editing the chapters, since a review on that row can
  otherwise be carried to an edited sentence citing the same source.
- Quarto chapters audit correctly: with
  `pattern = "^[0-9]{4}-.*\\.qmd$"`, a chapter is ordered and named by
  its number, and a cross-reference such as `@sec-habitat` or
  `@fig-temp` (any of Quarto’s 21 types) is not read as a citation. An
  `.Rmd` reads every key as before. An audit already written from `.qmd`
  files named each section by the whole file name, so its reviews do not
  join after this change
  ([\#73](https://github.com/NewGraphEnvironment/cred/issues/73)).
- [`?crd_store_connect`](https://newgraphenvironment.github.io/cred/reference/crd_store_connect.md)
  points to
  [`crd_store_push()`](https://newgraphenvironment.github.io/cred/reference/crd_store_push.md)
  for pushing a store, instead of calling it out of scope
  ([\#74](https://github.com/NewGraphEnvironment/cred/issues/74)).

## cred 0.16.0

- The review app has a **By claim** view: one row per claim, with a card
  per source beside it and **Mark all** to set one verdict on every
  source, plus a **Claim** filter in both views
  ([\#63](https://github.com/NewGraphEnvironment/cred/issues/63)).
- [`crd_aud_score()`](https://newgraphenvironment.github.io/cred/reference/crd_aud_score.md)
  writes `group_flag` on each row of a sentence citing several sources:
  `all_matched`, `mixed` (the claim may be credited to the wrong source)
  or `none_matched`. It is written afresh on every run, and the review
  app’s Save keeps a stored one in step with the verdicts
  ([\#63](https://github.com/NewGraphEnvironment/cred/issues/63)).
- When the audit CSV changed on disk, the review app’s Reload and Save
  offer **Reload and re-apply my edits**: another session’s run is kept
  and each unsaved verdict or note goes back on its row, and any edit
  the file now contradicts is listed
  ([\#64](https://github.com/NewGraphEnvironment/cred/issues/64)).

## cred 0.15.0

- cred is described by what it checks: whether the sources cited in a
  document you are writing support its claims
  ([\#71](https://github.com/NewGraphEnvironment/cred/issues/71)). The
  README now covers the evidence store beside the audit, with a worked
  example on the toy data, and drops a roadmap of shipped work
  ([\#34](https://github.com/NewGraphEnvironment/cred/issues/34)).
- New
  [`crd_hook_install()`](https://newgraphenvironment.github.io/cred/reference/crd_hook_install.html)
  adds a git pre-commit hook to a report repository: it stops a commit
  whose staged audit CSV holds a claim that turned `no_match` in that
  commit (one already committed, or a person’s `no`, does not block),
  and runs
  [`crd_aud_upd()`](https://newgraphenvironment.github.io/cred/reference/crd_aud_upd.md)
  when a chapter is staged, leaving the result unstaged. The check
  itself is
  [`crd_hook_check()`](https://newgraphenvironment.github.io/cred/reference/crd_hook_check.md)
  ([\#3](https://github.com/NewGraphEnvironment/cred/issues/3)).
- [`crd_aud_write()`](https://newgraphenvironment.github.io/cred/reference/crd_aud_write.md)
  and
  [`crd_aud_upd()`](https://newgraphenvironment.github.io/cred/reference/crd_aud_upd.md)
  match `exclude` against each chapter’s file name, not its whole path,
  so a report under a folder named like an excluded chapter
  (`references/`, say) no longer has every chapter skipped.
- New
  [`vignette("audit-trail")`](https://newgraphenvironment.github.io/cred/articles/audit-trail.md):
  the commit loop, reading what changed between two commits, tracing
  when a claim’s verdict changed, and keeping diffs readable
  ([\#17](https://github.com/NewGraphEnvironment/cred/issues/17)).

## cred 0.14.0

- The audit has one row per sentence and key: a key cited in two
  sentences of a paragraph gets a row for each, so each claim is checked
  against its source on its own, where before the pair shared one row,
  one passage and one verdict
  ([\#65](https://github.com/NewGraphEnvironment/cred/issues/65)).
- The first
  [`crd_aud_upd()`](https://newgraphenvironment.github.io/cred/reference/crd_aud_upd.md)
  after upgrading splits each row that held several sentences: a `yes`
  goes to each sentence with its quote and page; a `no`, `corrected` or
  `context` does not say which sentence it was about, so those rows come
  back unreviewed and a warning names each; notes go to every sentence;
  a machine verdict is cleared. Run it before editing the Rmd, then
  [`crd_aud_verify_all()`](https://newgraphenvironment.github.io/cred/reference/crd_aud_verify_all.md)
  and
  [`crd_aud_score()`](https://newgraphenvironment.github.io/cred/reference/crd_aud_score.md).
- [`crd_aud_upd()`](https://newgraphenvironment.github.io/cred/reference/crd_aud_upd.md)
  carries a review to an edited sentence by similarity only between
  single claims: a row holding one sentence that cites the key once, and
  a sentence that stands alone. Editing a list item, a paragraph whose
  citing sentence is too short to stand alone, or a sentence citing the
  same source twice now names its review for you to redo (a machine
  verdict is cleared for
  [`crd_aud_verify_all()`](https://newgraphenvironment.github.io/cred/reference/crd_aud_verify_all.md)),
  where earlier releases carried it, sometimes onto the wrong claim.

## cred 0.13.0

- **A store records the Zotero item each document belongs to**
  ([\#53](https://github.com/NewGraphEnvironment/cred/issues/53)). A
  document was known only by its attachment’s path, which changes when a
  PDF is attached again, and carried no library.
  [`crd_store_build()`](https://newgraphenvironment.github.io/cred/reference/crd_store_build.md)
  and
  [`crd_store_update()`](https://newgraphenvironment.github.io/cred/reference/crd_store_update.md)
  now keep, for each document, the parent item’s key and library, the
  attachment key, and the item’s version and modification time when it
  was read.
  [`crd_search()`](https://newgraphenvironment.github.io/cred/reference/crd_search.md)
  returns `item_key` and `library` beside `citation_key`, and the new
  [`crd_store_check()`](https://newgraphenvironment.github.io/cred/reference/crd_store_check.html)
  says which documents’ items are trashed (merged items go there),
  missing or changed since, and which documents’ attachments are gone
  from their item.
- **[`crd_search()`](https://newgraphenvironment.github.io/cred/reference/crd_search.md)
  says which PDF pages a hit is on**
  ([\#56](https://github.com/NewGraphEnvironment/cred/issues/56)). The
  markdown reader keeps no page break, so each page is located in the
  stored text at ingest, and `page` and `page_end` give the range a
  passage can lie on: its page where the pages around it were located, a
  wider range where one was not. A page counts as located only where its
  start follows the previous page’s end within 30 words of the stored
  text, and a passage on those few words (a footer, a page number, a
  running head) reads as the earlier page. 82.4 % of pages were located
  across 25 sampled PDFs. The page is the PDF’s own, counted from 1, not
  the number printed on it.
- [`crd_search()`](https://newgraphenvironment.github.io/cred/reference/crd_search.md)
  gains four columns: `item_key` and `library` after `citation_key`, and
  `page` and `page_end` after `end`, so code that picks its columns by
  position needs updating. A store built before this release returns
  `NA` in all four, and
  [`crd_store_check()`](https://newgraphenvironment.github.io/cred/reference/crd_store_check.md)
  reads its documents as not recorded, until it is rebuilt with
  [`crd_store_build()`](https://newgraphenvironment.github.io/cred/reference/crd_store_build.md);
  [`crd_store_update()`](https://newgraphenvironment.github.io/cred/reference/crd_store_update.md)
  records the items of the documents it keeps, but reads no page without
  reading the document again.

## cred 0.12.0

- **Zotero reads see commits still in Zotero’s write-ahead log**
  ([\#45](https://github.com/NewGraphEnvironment/cred/issues/45)).
  Zotero 10 keeps `zotero.sqlite` in WAL mode, and cred’s immutable read
  of the main file missed every commit Zotero had not yet checkpointed,
  such as the items and attachments a sync had just brought in, so a
  store built soon after a sync could quietly hold an older library.
  When a log with commits in it sits beside the database, every cred
  read now takes a consistent copy of the database and its log, folded
  into one file, and reads that. The copy is kept only if neither file
  changed while it was taken, and is retried a few times. The new
  [`crd_zot_snapshot()`](https://newgraphenvironment.github.io/cred/reference/crd_zot_snapshot.html)
  takes the same copy for code of your own that reads Zotero.

## cred 0.11.0

- **[`crd_cit_ext_rmd()`](https://newgraphenvironment.github.io/cred/reference/crd_cit_ext_rmd.md)
  joins each paragraph’s lines before taking a key’s sentence**, so Rmd
  hard-wrapped at a fixed width gives whole sentences instead of the one
  line a key sits on
  ([\#36](https://github.com/NewGraphEnvironment/cred/issues/36)). On
  such Rmd,
  [`crd_aud_verify_all()`](https://newgraphenvironment.github.io/cred/reference/crd_aud_verify_all.md)
  used to search each source for a fragment and file unrelated passages
  as `auto`. Lines with no blank line between them are one paragraph, so
  a key cited in two sentences of a paragraph is one row holding both,
  as it already was for Rmd written one paragraph per line.
  - The first
    [`crd_aud_upd()`](https://newgraphenvironment.github.io/cred/reference/crd_aud_upd.md)
    after upgrading carries reviews across: the rows written from each
    line of a hard-wrapped paragraph are matched, by exact text, to its
    whole sentence. A human verdict comes with them only when every line
    matched and all hold the same one; otherwise the joined row is left
    unreviewed, with a warning, and its notes are kept. A line edited
    since the audit was written matches nothing, so a paragraph edited
    before upgrading comes back unreviewed, and a warning names every
    review that update could not carry. A machine verdict (`auto`,
    `no_match`, `abstract_match`) is cleared, because it was matched
    against a fragment, so the next
    [`crd_aud_verify_all()`](https://newgraphenvironment.github.io/cred/reference/crd_aud_verify_all.md)
    matches the sentence.
  - YAML front matter is no longer read as prose, and a blockquote’s
    lines are joined without their `>` markers.
- **[`crd_aud_verify_abstract()`](https://newgraphenvironment.github.io/cred/reference/crd_aud_verify_abstract.md)
  also checks `no_match` rows against the abstract**, recording `ok`,
  `fail` or `no_abstract` in a new `abstract_check` column without
  changing `verified`
  ([\#9](https://github.com/NewGraphEnvironment/cred/issues/9)).
  [`crd_aud_score()`](https://newgraphenvironment.github.io/cred/reference/crd_aud_score.md)
  scores a `no_match` row whose abstract fits at 2
  (`no_match_abstract_ok`) and one whose abstract does not at 1
  (`no_match_abstract_fail`). `check_no_match = FALSE` restores the old
  behaviour. Rows it changes have their score cleared, so the next
  [`crd_aud_score()`](https://newgraphenvironment.github.io/cred/reference/crd_aud_score.md)
  scores them afresh.
- **Rows of a claim citing several sources share a `claim_group`**,
  numbered by
  [`crd_aud_write()`](https://newgraphenvironment.github.io/cred/reference/crd_aud_write.md)
  in document order and kept by
  [`crd_aud_upd()`](https://newgraphenvironment.github.io/cred/reference/crd_aud_upd.md),
  which numbers a new claim after the existing ones so nothing is
  renumbered
  ([\#21](https://github.com/NewGraphEnvironment/cred/issues/21)). In
  [`crd_aud_review()`](https://newgraphenvironment.github.io/cred/reference/crd_aud_review.md),
  a claim’s rows sit together, and the detail panel lists every source
  it cites, with its verdict, score, quote and abstract check, whatever
  the status filter hides. The grouped view and batch actions are
  [\#63](https://github.com/NewGraphEnvironment/cred/issues/63).
- **[`crd_aud_review()`](https://newgraphenvironment.github.io/cred/reference/crd_aud_review.md)
  notices when another session rewrites the CSV**, has a Reload CSV
  button, and asks before reloading over unsaved edits or saving over a
  changed file
  ([\#18](https://github.com/NewGraphEnvironment/cred/issues/18)).
- [`crd_aud_upd()`](https://newgraphenvironment.github.io/cred/reference/crd_aud_upd.md)’s
  fuzzy match no longer gives an unreviewed row that matched exactly the
  review of a similar neighbouring row. Each row takes the old row it
  fits best, or nothing when that row is unreviewed or already taken,
  and a review that several edited sentences match goes to none of them.
  A warning names every review (a human verdict, or notes) that an
  edited sentence resembled but did not take, so it can be done again.
- In
  [`crd_aud_review()`](https://newgraphenvironment.github.io/cred/reference/crd_aud_review.md),
  an `abstract_match` row keeps its status when only its notes are
  edited. It used to become `auto`, because `abstract_match` was missing
  from the status dropdown.

## cred 0.10.0

- **`crd_search(method = "hybrid")` now stops when it cannot embed the
  query**, instead of returning BM25 rows
  ([\#47](https://github.com/NewGraphEnvironment/cred/issues/47)). The
  fallback warned only once per reason and store, so later degraded
  searches in a session returned keyword results that looked like
  semantic ones. The error carries the `cred_retrieval_error_<reason>`
  classes that `method = "vss"` raises. Pass `fallback = "bm25"` to keep
  the old behaviour, or `method = "bm25"` for keyword search outright. A
  script that searches with no embedding service running now errors.
- [`crd_store_build()`](https://newgraphenvironment.github.io/cred/reference/crd_store_build.md)
  and
  [`crd_store_update()`](https://newgraphenvironment.github.io/cred/reference/crd_store_update.md)
  show ragnar’s per-file progress again in an interactive session
  (`progress`, default
  [`rlang::is_interactive()`](https://rlang.r-lib.org/reference/is_interactive.html);
  [\#49](https://github.com/NewGraphEnvironment/cred/issues/49)). ragnar
  0.4.0 prints each file name literally. Each line names a file’s full
  local path, so it stays off in scripts whose output is kept as a log.
- A document whose worker crashed is reported with the reason from
  ragnar’s own per-file report, not from its warning
  ([\#51](https://github.com/NewGraphEnvironment/cred/issues/51)).
- `R CMD check` passes with no warnings, and CI fails on a new one
  ([\#32](https://github.com/NewGraphEnvironment/cred/issues/32),
  [\#38](https://github.com/NewGraphEnvironment/cred/issues/38)).
  `tibble` is now declared in `Imports`, `openxlsx` in `Suggests`, and
  cred depends on R \>= 4.1.0, which its code already needed.
- [`crd_store_push()`](https://newgraphenvironment.github.io/cred/reference/crd_store_push.md)
  takes `notes`, a free-text caveat written into the store’s manifest
  entry ([\#26](https://github.com/NewGraphEnvironment/cred/issues/26)).
  A later push without `notes` keeps it, so a caveat no longer has to
  ride in `built_by`.

## cred 0.9.0

- `crd_store_push(dry_run = TRUE)` prints only the selected store’s
  manifest entry by default, while still listing all store names, so a
  logged dry run carries no other store’s provenance
  ([\#54](https://github.com/NewGraphEnvironment/cred/issues/54)). Set
  `show_full_manifest = TRUE` to print every entry.

## cred 0.8.1

- [`crd_store_update()`](https://newgraphenvironment.github.io/cred/reference/crd_store_update.md)
  leaves a store the size a fresh
  [`crd_store_build()`](https://newgraphenvironment.github.io/cred/reference/crd_store_build.md)
  would ([\#48](https://github.com/NewGraphEnvironment/cred/issues/48)).
  Each update rebuilt the search indexes inside the file, and duckdb
  keeps the space it frees, so updated stores carried 32 to 76 % free
  space that every
  [`crd_store_connect()`](https://newgraphenvironment.github.io/cred/reference/crd_store_connect.md)
  downloaded. The update now copies the store into a fresh file and
  builds the indexes once there. On a 924 MB store it was also faster
  (34 s against 75 s). A store written before ragnar 0.4.0 no longer
  grows when an update upgrades it. While an update runs, up to three
  files the size of the store sit side by side.

## cred 0.8.0

cred now supports one ragnar: the CRAN release, 0.4.0 or later
([\#43](https://github.com/NewGraphEnvironment/cred/issues/43)). It had
installed ragnar’s development branch, so CI tested a different ragnar
from the one users had, and a fix that passed every local test failed in
CI.

- `ragnar (>= 0.4.0)` replaces the development branch. The store
  functions refuse an older ragnar with a message giving both versions;
  update it with `pak::pak("ragnar")` and restart R.
- Every ragnar can read every store, but ragnar 0.4.0 upgrades a store
  written by an older ragnar as soon as it opens it read-write, even if
  nothing is then written. The file grows (about 1.85x on two real
  stores), its md5 no longer matches the manifest, and its cosine and
  inner-product indexes can go unused until the index is rebuilt.
  `crd_store_connect(read_only = FALSE)` now warns before opening such a
  store.
  [`crd_store_update()`](https://newgraphenvironment.github.io/cred/reference/crd_store_update.md)
  upgrades a store only when it changes it, and rebuilds the index, so
  search on the result works as on a fresh build.
- **Update cred everywhere a shared store is used.** Once a store has
  been upgraded, or rebuilt under ragnar 0.4.0, cred 0.7.0 or older with
  ragnar 0.3.x cannot ingest into it
  ([`crd_store_update()`](https://newgraphenvironment.github.io/cred/reference/crd_store_update.md)
  fails); reading still works.
- The manifest entry
  [`crd_store_push()`](https://newgraphenvironment.github.io/cred/reference/crd_store_push.md)
  writes now records `ragnar_version`, the ragnar that last built or
  updated the store, which
  [`crd_store_build()`](https://newgraphenvironment.github.io/cred/reference/crd_store_build.md)
  and
  [`crd_store_update()`](https://newgraphenvironment.github.io/cred/reference/crd_store_update.md)
  stamp into the store, and `store_schema` (`"0.4.0"` or `"pre-0.4.0"`).
  A store built before the stamp is recorded with the pushing session’s
  ragnar, with a warning, unless its schema rules that ragnar out; then
  no version is recorded.

## cred 0.7.0

[`crd_store_update()`](https://newgraphenvironment.github.io/cred/reference/crd_store_update.md)
brings a built evidence store up to date with Zotero without rebuilding
it ([\#44](https://github.com/NewGraphEnvironment/cred/issues/44)).
Adding one paper to a 263-document store had cost a 26-minute rebuild;
the update reads and embeds only the PDFs that are new or changed, and
removes the documents whose source no longer resolves.

- Sources resolve exactly as in
  [`crd_store_build()`](https://newgraphenvironment.github.io/cred/reference/crd_store_build.md),
  and documents are matched by their Zotero `storage/<key>/<file>`, so a
  store built on a machine whose Zotero lives elsewhere updates cleanly.
- A changed PDF is seen by its md5, which
  [`crd_store_build()`](https://newgraphenvironment.github.io/cred/reference/crd_store_build.md)
  and
  [`crd_store_update()`](https://newgraphenvironment.github.io/cred/reference/crd_store_update.md)
  now record in a `cred_sources` table inside the store. A stored file
  with no record is recorded as it is now, and the update says it cannot
  vouch for earlier changes to it.
- The update works on a copy and replaces the store only when finished,
  so a failure, or a result with no documents, leaves the store as it
  was. When nothing changes, the file is not written and its md5 does
  not move.
- It embeds with the store’s own recorded embedder, and only when
  something is to be ingested: a removal needs no embedding service. A
  PDF that resolves but cannot be read on this machine keeps its stored
  document.

## cred 0.6.0

[`crd_store_build()`](https://newgraphenvironment.github.io/cred/reference/crd_store_build.md)
no longer loses a whole build to one PDF it cannot read or one chunk the
embedding model refuses
([\#35](https://github.com/NewGraphEnvironment/cred/issues/35)). The
model’s limit is in tokens, and characters do not predict it: a figure
rendered as a run of `•` glyphs is refused by `nomic-embed-text` where
longer prose is not, so no cap on chunk length could have caught it. And
markitdown’s text for some PDFs carries a NUL byte, which R cannot hold.

- A PDF markitdown cannot read is read with pdftools instead, without
  markdown headings. A PDF neither can read is skipped and named in a
  warning.
- A chunk the model refuses as longer than its context is split by
  character range until each part embeds; a part still refused at 64
  characters is left out and named.
- A failure of the embedding service itself still stops the build and
  leaves no store.
- ragnar’s own progress output is off during the build, because it does
  not handle every file name safely. The build says what it ingested,
  read differently, split or skipped when it ends.
- The return value lists only the files actually ingested, as
  documented.
- Works with ragnar 0.3.x and with its development branch, which report
  a failed worker differently.

## cred 0.5.0

A citation key names an item only within one Zotero library, and the
lookups behind the audit and
[`crd_store_build()`](https://newgraphenvironment.github.io/cred/reference/crd_store_build.md)
treated it as global. They took whichever attachment had the highest
itemID, so a store could hold another library’s copy of a paper, a file
in the trash, or an appendix in place of the report, and the build
output said nothing
([\#40](https://github.com/NewGraphEnvironment/cred/issues/40)).

- **`library`** on
  [`crd_zot_src_lookup()`](https://newgraphenvironment.github.io/cred/reference/crd_zot_src_lookup.md),
  [`crd_zot_abstract_lookup()`](https://newgraphenvironment.github.io/cred/reference/crd_zot_abstract_lookup.md),
  [`crd_store_build()`](https://newgraphenvironment.github.io/cred/reference/crd_store_build.md),
  [`crd_aud_verify_all()`](https://newgraphenvironment.github.io/cred/reference/crd_aud_verify_all.md)
  and
  [`crd_aud_verify_abstract()`](https://newgraphenvironment.github.io/cred/reference/crd_aud_verify_abstract.md):
  `"user"`, a group name or a groupID, defaulting to
  `getOption("cred.zotero_library")`. Zotero’s internal libraryID is
  refused because it differs between machines. With no library set, a
  key found in more than one library now warns and resolves to nothing,
  where it used to resolve silently.
- **Ambiguity is reported, never guessed.** A key on more than one live
  item is left unresolved with a warning naming the remedy. A collection
  name matching several collections is an error listing each by path,
  and a `parent/child` path picks one.
- **The trash is never a source**: trashed items, attachments and
  collections are excluded, and linked URLs are not files.
- **One file per key for the audit, every PDF for a store.**
  [`crd_zot_src_lookup()`](https://newgraphenvironment.github.io/cred/reference/crd_zot_src_lookup.md)
  takes the attachment Zotero itself opens (PDF first, so an item with a
  Word file and a PDF now gives the PDF) and names the files it left
  out.
  [`crd_store_build()`](https://newgraphenvironment.github.io/cred/reference/crd_store_build.md)
  ingests every live PDF of an item, so appendices are searchable,
  returns one row per file, and lists every collection member it leaves
  out with the reason.
- **Citation.** [`citation()`](https://rdrr.io/r/utils/citation.html)
  and `CITATION.cff` cite the package by its Zenodo concept DOI and name
  New Graph Environment Ltd. as publisher. The entry’s key is the
  package name and its note reads “Version x”, so
  [`knitr::write_bib()`](https://rdrr.io/pkg/knitr/man/write_bib.html)
  keeps it. `CITATION.cff` is no longer shipped in the tarball.
- The small hex logo’s name no longer overlaps its icon.

## cred 0.4.0

[`crd_store_connect()`](https://newgraphenvironment.github.io/cred/reference/crd_store_connect.md)
verified a store by comparing its md5 against the shared manifest, and
that compare cannot see the failure it was being credited with. It
answers *“is this the file the manifest describes”* — stale, truncated,
locally rebuilt. A store whose embedding model moved underneath it has
**exactly** the bytes the manifest recorded, so the compare is
structurally unable to see it, and a search against such a store answers
differently while looking healthy.

- **A connect-time embedding check**, `check_model`, on by default. The
  load-bearing half is a probe, and it runs the store’s **own recorded
  embedder** — ragnar unserialises `embed_func` out of the store — so
  this is not a model name rebuilt from a string, it is the function
  that will actually embed queries. Its width against the store’s own
  `embedding_size` is exactly the condition that otherwise surfaced
  downstream as a `cred_retrieval_fallback_dimension` warning from
  [`crd_search()`](https://newgraphenvironment.github.io/cred/reference/crd_search.md)
- **Severity tracks the evidence.** A confirmed width difference is an
  error, with `check_model = FALSE` as the escape and a message saying
  BM25 is unaffected — lexical retrieval needs no embedding, so refusing
  to hand back such a store without naming that would remove a working
  path. A manifest `embedding_model` label that disagrees with the
  store’s own record is a warning: that label comes from whoever pushed
  the store, and
  [`crd_store_push()`](https://newgraphenvironment.github.io/cred/reference/crd_store_push.md)
  falls back to `CRED_EMBED_MODEL` when it cannot read the store. A
  probe that could not run is not evidence about the store at all, and
  is reported once per session per reason and store. No recorded
  embedder, or no readable size, is skipped in silence
- **The two checks are layers, not one replacing the other**, and
  [`?crd_store_connect`](https://newgraphenvironment.github.io/cred/reference/crd_store_connect.md)
  now says which sees what. Width is the detectable part: a model whose
  weights changed while its dimension stayed the same is invisible to
  every check in this package, and the docs say so rather than implying
  completeness. A mismatch arising *after* a successful connect — the
  model re-pulled mid-session, `@embed` replaced on the object — is
  outside both and still surfaces through
  [`crd_search()`](https://newgraphenvironment.github.io/cred/reference/crd_search.md)
- **The manifest’s `embedding_size` is deliberately not compared.**
  [`crd_store_push()`](https://newgraphenvironment.github.io/cred/reference/crd_store_push.md)
  reads it from the store itself, so on every `verify = TRUE` path a
  matching md5 already implies a matching size. The issue proposed
  comparing both; only the model label adds anything
- **The probe executes code recorded in the store**, which is new
  behaviour for a function that previously only unserialised. ragnar
  pins the *model* into that function but not `base_url`, so for an
  Ollama-built store the probe never leaves the machine — while a store
  built with `embed_openai()` or an explicit remote URL makes a billed
  third-party request on every connect. Documented, and
  `check_model = FALSE` opts out
- **One remedy mapping, shared by every caller.** `.crd_ollama_check()`
  printed `ollama serve` **and** `ollama pull` for every error, so a 500
  from a running server was reported as something starting it would fix
  — and
  [`crd_search()`](https://newgraphenvironment.github.io/cred/reference/crd_search.md)
  and
  [`crd_store_build()`](https://newgraphenvironment.github.io/cred/reference/crd_store_build.md)
  gave different accounts of the same dead port. Both now compose the
  classifier
  [\#29](https://github.com/NewGraphEnvironment/cred/issues/29) built.
  The build-time path also keeps the condition rather than reducing it
  to [`conditionMessage()`](https://rdrr.io/r/base/conditions.html) at
  the catch, which had discarded the class the classifier dispatches on,
  and names the model the caller asked for instead of falling through to
  a hardcoded default
- **`crd_search(method = "vss")` classifies instead of raising bare.** A
  width-mismatched store answered with
  `Binder Error: array_cosine_distance(...)` and no diagnosis. Erroring
  is still correct — vss is semantic retrieval and nothing else, so
  there is nothing to fall back to — but the error now carries the
  shared remedy, a `cred_retrieval_error_<reason>` subclass matching the
  fallback warning’s scheme, and the original condition as an rlang
  `parent`
- `testthat` moves to `>= 3.2.0` for
  `local_mocked_bindings(.package = )`, which errors rather than
  skipping on an older install

## cred 0.3.2

`crd_search(method = "hybrid")` caught every semantic-retrieval failure
and prescribed one remedy: start Ollama. The cause was reported, so the
warning was recoverable, but the advice was wrong for anything that was
not a connection failure — and actively misleading for the one case that
matters most.

An embedding-width mismatch means the store was built against a
different embedding model than the one answering queries — the “answers
differently while looking healthy” condition verification exists to
catch, and the one
[`crd_store_connect()`](https://newgraphenvironment.github.io/cred/reference/crd_store_connect.md)
could not then see (the compare was md5, and such a store has exactly
the bytes the manifest recorded; the connect-time check arrived in
0.4.0). Reached through the fallback it produced a warning telling you
to start a service that was already running, and then returned results,
with nothing saying the store was suspect.

*This paragraph originally said the md5 verification existed to catch
that condition, which contradicted the bullet eighteen lines below it in
the same release note. Corrected in 0.4.0.*

- The failure is classified by condition **class** wherever one exists,
  which is stable in a way httr2’s wording, curl’s wording and the
  session locale are not. `httr2_failure` is a request that got no
  answer; `httr2_http` is a service that answered and refused — so it is
  running, and only the `ollama pull` half of the old advice applies.
  Both reach
  [`crd_search()`](https://newgraphenvironment.github.io/cred/reference/crd_search.md)
  unwrapped. Only the width mismatch needs message matching, and the
  text it matches is a duckdb binder error, not an Ollama one
- A width mismatch names the width and model the store itself records,
  says to treat the store as unverified, and prescribes the comparison
  that can actually see the condition — what the store records against
  what the service now returns, then a re-pull or
  [`crd_store_build()`](https://newgraphenvironment.github.io/cred/reference/crd_store_build.md).
  It deliberately does **not** send you to
  [`crd_store_connect()`](https://newgraphenvironment.github.io/cred/reference/crd_store_connect.md):
  that verification is an md5 compare against the manifest, and a store
  whose embedding model moved underneath it has exactly the bytes the
  manifest recorded, so the compare is structurally unable to see it.
  Prescribing it would have been a remedy that cannot detect the
  condition, which is the defect this release fixes.
  [`?crd_store_connect`](https://newgraphenvironment.github.io/cred/reference/crd_store_connect.md)
  no longer claims otherwise, and the missing connect-time check is
  [\#30](https://github.com/NewGraphEnvironment/cred/issues/30)
- The diagnosis is also stated more narrowly than the issue framed it. A
  connected store embeds queries with the embedder ragnar unserialises
  out of the store itself, so a mismatch is not “you queried with a
  different model” — it is that the model that name resolves to on this
  machine is no longer the one the store was built with
- A reply from the service is classified by status **and body**. Only a
  404 *whose body names a model* means the model is absent — a 404 is
  also what a wrong path prefix returns, from a server holding every
  model you asked for — so `cred_retrieval_fallback_service` carries
  every other reply and prescribes nothing. An HTTP error that arrives
  with **no status class on it** lands there too:
  [`ragnar::embed_ollama()`](https://ragnar.tidyverse.org/reference/embed_ollama.html)
  parses the error body as JSON inside httr2’s own error handler, so an
  HTML 502 from a reverse proxy loses the class, and without that route
  it would have been reported as a possibly-corrupt store and sent the
  user to re-download it
- Any model name that reaches a suggested command is checked against
  Ollama’s own grammar first. Both candidates are untrusted: the name in
  a 404 body is remote text, and so is the one a store records, because
  stores are downloaded from a shared bucket
- A remedy names the model that was actually refused — the service names
  it in its own 404 body — falling back to the one the store records,
  and only then to the package default. The connection branch no longer
  hardcodes `nomic-embed-text` either
- An unrecognised failure reports its cause verbatim and prescribes no
  remedy beyond confirming the file is the one the manifest describes,
  which is the one thing md5 *can* answer
- Warnings are subclassed `cred_retrieval_fallback_<reason>`, all
  inheriting `cred_retrieval_fallback`, so a caller can act on the
  reason without grepping a message.
  [`?crd_search`](https://newgraphenvironment.github.io/cred/reference/crd_search.md)
  lists them
- They fire once per session per reason **and** per store. Keyed on the
  store alone a mismatch met after a connection failure would be
  swallowed as a repeat, which is the same diagnosis loss arriving by
  another route

Every failure still falls back to BM25 and the `method` column still
reports `"bm25"`, so no search that worked before this release behaves
differently — only what is said about one that degrades. Adds `rlang` to
Imports for the frequency guard, and raises the `testthat` floor to
3.1.8, which the suite already required.

Out of scope, filed as
[\#30](https://github.com/NewGraphEnvironment/cred/issues/30): the
build-side probe `.crd_ollama_check()` still conflates starting the
server with pulling the model, and `method = "vss"` raises its condition
unclassified.

## cred 0.3.1

[`crd_search()`](https://newgraphenvironment.github.io/cred/reference/crd_search.md)
errored on every store built with ragnar 0.3.0. Hybrid retrieval merges
adjacent retrieved chunks into one row and returns the per-chunk values
as **list** columns; `.crd_retrieval_score()` coerced them with
[`as.numeric()`](https://rdrr.io/r/base/numeric.html), which errors on a
multi-element cell. The
[`suppressWarnings()`](https://rdrr.io/r/base/warning.html) around it
read as a guard but could never have helped — coercing a list raises an
error, not a warning.

The misleading part was that the store itself was fine:
[`crd_store_connect()`](https://newgraphenvironment.github.io/cred/reference/crd_store_connect.md)
pulled and verified normally, so the failure looked like a store problem
to each consumer that hit it.

- Retrieval columns are reduced by an internal helper rather than
  coerced directly. A merged passage is scored by the **best** of its
  constituent chunks — highest for `bm25`, lowest for `cosine_distance`
  — so a row is never scored on a chunk that metric never retrieved, nor
  attributed to the wrong metric because the leading chunk happened to
  be unscored. Both retrieval shapes read one direction table, so they
  cannot disagree about which way a distance improves
- `chunk_id`, `start`, `end`, `origin` and `text` take the same path.
  `origin` matters beyond tidiness: `.crd_zot_key_from_path()` calls
  [`dirname()`](https://rdrr.io/r/base/basename.html), which errors on a
  list rather than degrading to `NA`
- A column absent from the frame — `bm25` is missing entirely when
  nothing matched lexically — yields typed `NA`s rather than a
  zero-length column
- **[`crd_search()`](https://newgraphenvironment.github.io/cred/reference/crd_search.md)
  never returned rows best-match first**, and now says so.
  `ragnar_retrieve()` does not re-sort after merging, so rows arrive in
  document order; under `hybrid`, neighbouring rows can carry different
  metrics whose scores are not comparable, so no single ranking exists
  to return. The documentation previously promised otherwise, which made
  [`head()`](https://rdrr.io/r/utils/head.html) a silent wrong answer.
  [`?crd_search`](https://newgraphenvironment.github.io/cred/reference/crd_search.md)
  now shows how to rank within one metric
- A coercion that discards data warns instead of being silenced. The
  only such warning reachable is `NAs introduced by coercion`, which
  means a score column holds non-numeric data — suppressing it produced
  an all-`NA` `score`, the same silent failure this release is about

## cred 0.3.0

Writing the shared manifest.
[`crd_store_connect()`](https://newgraphenvironment.github.io/cred/reference/crd_store_connect.md)
could read and verify it; nothing could write it, and no committed
implementation wrote it correctly anywhere — the prior art rebuilt the
manifest from the current run alone and overwrote the remote copy,
silently orphaning every other store.

- [`crd_store_push()`](https://newgraphenvironment.github.io/cred/reference/crd_store_push.md)
  — upload a store and **merge** its entry into the shared manifest.
  Three refusals guard the ways it gets corrupted: an unreadable
  manifest aborts the push; every write is conditional (ETag on update,
  `--if-none-match "*"` on create, so two simultaneous first pushes
  cannot overwrite one another); and a store whose embedding differs
  from the corpus is refused
- The embedding model is read from the store’s own serialized
  `embed_func`, so it describes the artifact rather than the machine
  doing the pushing
- Absence is established with `s3api head-bucket` + `head-object` rather
  than inferred from `aws s3 cp`, which reports a missing key and a
  nonexistent bucket identically — a wrong prefix would otherwise look
  like a first push
- Provenance records the repository that built the store, read from the
  store’s own directory
- `.crd_aws()` returns the exit status, and keeps stderr out of stdout
  for probes whose output is parsed

## cred 0.2.0

Corpus-wide evidence retrieval. Token-overlap search answers whether
*one* known source supports a claim; this release adds a second tier
that searches an entire indexed corpus and returns citable passages.

- [`crd_search()`](https://newgraphenvironment.github.io/cred/reference/crd_search.md)
  — retrieve passages from a ragnar store, labelled with the Zotero
  citation key rather than a machine-local file path. Falls back from
  hybrid to BM25 with a warning when Ollama is unreachable
- [`crd_store_connect()`](https://newgraphenvironment.github.io/cred/reference/crd_store_connect.md)
  — resolve a store by name, verifying its md5 against the shared
  manifest before opening and downloading atomically when it does not
  match
- [`crd_store_build()`](https://newgraphenvironment.github.io/cred/reference/crd_store_build.md)
  — build a store from a Zotero collection or an explicit set of
  citation keys, always pinning the embedding model
- The ragnar stack (`ragnar`, `DBI`, `duckdb`) is in `Suggests` and
  guarded at call time, so the audit workflow does not require a DuckDB
  install
- The store source is read from `getOption("cred.store_source")` or
  `CRED_STORE_SOURCE`, with no default and no bucket address in the
  package
- `planning/`, `CLAUDE.md` and `.claude/` no longer ship in the built
  tarball

## cred 0.1.0

First stable release. Core citation audit pipeline for detecting
hallucinated or misattributed citations in LLM-assisted bookdown
reports.

- Extract citations and surrounding sentences from Rmd files
- Verify claims against PDF and docx source documents via token overlap
- Resolve inline R expressions before matching
- Abstract fallback for sources without full text
- Risk scoring and claim type classification
- Top-N candidate passages stored as JSON for review
- Interactive Shiny review app with collapsible candidate panel
- Incremental CSV updates with fuzzy join to preserve human edits
