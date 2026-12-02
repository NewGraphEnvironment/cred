# cred — Citation Review and Evidence Documentation

`cred` checks whether the sources cited in a document you are writing
support the claims it makes.

For every citation in a report, paper, memo or chapter, `cred` finds the
cited source, locates the passage that best matches the claim, and puts
it beside the claim so a person can judge whether the source supports
it. That catches the failure LLM-assisted drafting introduces: a real
citation attached to a claim the source does not make, such as a
transposed number or a finding from another paper. Across a whole
reference collection, its evidence store answers the question the other
way round: which sources support a claim, and where. Both serve one
decision, whether a restoration plan or monitoring report says only what
its evidence says.

## Installation

``` r

pak::pak("NewGraphEnvironment/cred")
```

Functions still change between releases;
[NEWS](https://newgraphenvironment.github.io/cred/news/index.html) says
what changed. To stay on one release, pin its tag:

``` r

pak::pak("NewGraphEnvironment/cred@v0.17.0")
```

## Example

A chapter with two claims citing one source, checked against the toy PDF
and Zotero database that ship with the package. The first claim is in
the source; the second is not:

``` r

library(cred)

rmd_dir <- tempfile("report_")
dir.create(rmd_dir)
writeLines(c(
  "# Habitat Quality",
  "",
  "Of 1,200 road-stream crossings assessed, 38% were full or partial barriers to adult chinook migration [@smith2020SalmonHabitat].",
  "",
  "The Pacific Salmon Treaty allocates harvest between Canada and the United States [@smith2020SalmonHabitat]."
), file.path(rmd_dir, "0100-habitat.Rmd"))

audit <- tempfile(fileext = ".csv")
crd_aud_write(rmd_dir, out_file = audit)
crd_aud_verify_all(audit, zotero_dir = system.file("extdata", package = "cred"),
                   library = "user")

d <- readr::read_csv(audit, show_col_types = FALSE)
passage <- gsub("\\s+", " ", d$quote)
knitr::kable(data.frame(
  verified = d$verified,
  claim    = d$paraphrase,
  passage  = ifelse(is.na(passage), "", paste0(substr(passage, 1, 140), "..."))
))
```

| verified | claim | passage |
|:---|:---|:---|
| auto | Of 1,200 road-stream crossings assessed, 38% were full or partial barriers to adult chinook migration \[@smith2020SalmonHabitat\]. | Fish passage assessments at 1,200 road−stream crossings found that 38 percent were rated as full or partial barriers to adult chinook migrat… |
| no_match | The Pacific Salmon Treaty allocates harvest between Canada and the United States \[@smith2020SalmonHabitat\]. |  |

The first claim is `auto`: a passage matched, shown for a person to
confirm. The second is `no_match`: no passage in the source matches it.
The paper is about freshwater habitat and says nothing about harvest
allocation, so this is the claim to read first.

## The audit workflow

``` R
Rmd files  →  audit CSV  →  eval inline  →  verify  →  score  →  review app
```

**1. Generate the audit CSV** — one row per sentence and source it
cites, with the sentence as `paraphrase`:

``` r

crd_aud_write(rmd_dir = ".", out_file = "qa/citation_audit.csv")
```

**2. Resolve inline R expressions** — if paraphrases contain inline R
spans (e.g., backtick-r-var-backtick), evaluate them in your current
session. Source your project’s setup chunks first so the variables
exist:

``` r

source("scripts/packages.R")
source("scripts/functions.R")
crd_aud_eval_inline("qa/citation_audit.csv")
```

The raw paraphrase is preserved; resolved values go in
`paraphrase_eval`. Scoring and matching use `paraphrase_eval` when
available.

**3. Auto-fill quotes from source documents** — queries your local
Zotero database for PDF/docx attachments, searches each one for the
best-matching passage, fills `quote`, `page_or_section`, and
`verified = "auto"`. Top-3 candidate passages are stored as JSON in
`candidate_quotes`:

``` r

crd_aud_verify_all("qa/citation_audit.csv")
```

**4. Abstract fallback for remaining NA rows** — for citations with no
local file, scores the Zotero abstract against the paraphrase. Sets
`verified = "abstract_match"` if the abstract is in the same domain as
the claim:

``` r

crd_aud_verify_abstract("qa/citation_audit.csv")
```

**5. Score for review priority** — adds `review_score` (1–6) and
`review_flag`. Lower scores are more suspect:

``` r

crd_aud_score("qa/citation_audit.csv")
```

**6. Launch the review app** — paraphrase and quote side by side,
collapsible panel showing alternative candidate passages, dropdown to
set `verified`, text search filters, saves back to CSV:

``` r

crd_aud_review("qa/citation_audit.csv")
```

## What each `verified` value means

| Value | Meaning |
|----|----|
| `auto` | Machine-matched against source file — awaiting your review |
| `abstract_match` | Matched against Zotero abstract — no full text available |
| `yes` | Reviewed and confirmed accurate |
| `no` | Claim not supported by source |
| `corrected` | Claim was wrong; you fixed it in the Rmd |
| `no_match` | Source exists but paraphrase did not score above threshold |
| `context` | Citation provides context, not a direct factual claim |
| `NA` | No source file and no abstract in Zotero |

## Keeping the CSV up to date

After editing Rmd files:

``` r

# Add new citations and keep the reviews already made
crd_aud_upd("qa/citation_audit.csv")
```

A row whose `(section, citation_key, paraphrase)` is unchanged keeps
everything. A reworded sentence takes its old review by token similarity
(default threshold 0.4) when the old row and the new sentence are each a
single claim. A review it cannot carry is left behind, and its warnings
name reviews to redo, by the rule
[`?crd_aud_upd`](https://newgraphenvironment.github.io/cred/reference/crd_aud_upd.md)
states. The CSV is the current state and git history is the audit trail:
[`vignette("audit-trail")`](https://newgraphenvironment.github.io/cred/articles/audit-trail.md)
shows how to read it.
[`crd_hook_install()`](https://newgraphenvironment.github.io/cred/reference/crd_hook_install.md)
adds a pre-commit hook that runs this update when a chapter is staged
and stops a commit that adds a claim no passage in its source matches
(`no_match`).

## Searching a reference collection

The audit asks whether *this* source supports a claim. The evidence
store asks which sources in a collection do, and where: it holds the
full text of every PDF in a Zotero collection, searchable by meaning and
by words, and each passage it returns carries its citation key and the
range of pages it can lie on.

``` r

# Build once from a Zotero collection (needs Ollama and the ragnar, DBI and duckdb packages)
crd_store_build("data/rag/refs.duckdb", collection = "my-project", library = "user")

# A store on this machine; verify = FALSE skips the check against a shared copy
store <- crd_store_connect("data/rag/refs.duckdb", verify = FALSE)
res <- crd_search(store, "culvert outlet drop as a barrier to juvenile coho")
res[, c("citation_key", "page", "page_end", "text")]
```

[`crd_store_update()`](https://newgraphenvironment.github.io/cred/reference/crd_store_update.md)
brings a store up to date, reading only the files that are new or
changed, and
[`crd_store_check()`](https://newgraphenvironment.github.io/cred/reference/crd_store_check.md)
says which documents’ Zotero items have been trashed, removed or edited
since they were read. A team can share a built store:
[`crd_store_push()`](https://newgraphenvironment.github.io/cred/reference/crd_store_push.md)
uploads it, and
[`crd_store_connect()`](https://newgraphenvironment.github.io/cred/reference/crd_store_connect.md)
downloads it by name from the location set in
`options(cred.store_source = ...)`, checking its md5 against the shared
record and that its embedding model still returns vectors of the width
the store holds.

## What cred reads

`cred` reads citations written as pandoc citation keys (`[@smith2020]`)
in R Markdown, including bookdown, and in Quarto. The audit reads the
chapter files that match `pattern`, by default bookdown’s numbered
chapters (`0100-intro.Rmd`); for numbered Quarto chapters, pass
`pattern = "^[0-9]{4}-.*\\.qmd$"`, and Quarto’s cross-references
(`@sec-x`, `@fig-x`) are not read as citations. A citation inside an
HTML comment that opens and closes on one line (`<!-- ... -->`) is not
audited; one in a comment spread over several lines is still read, so it
gets a row to review. Measured on real reports, the audit reads the
citation keys pandoc renders, apart from a few rare forms such as an
email address in prose. Sources come from a local Zotero library,
through the citation keys Better BibTeX stores there.

`cred` queries the local Zotero SQLite database directly — no Zotero API
key needed, no network call. It opens the database read-only, so the
query never blocks a running Zotero process, and reads the commits
Zotero 10 keeps in its write-ahead log until it checkpoints them, such
as a sync’s new items
([`crd_zot_snapshot()`](https://newgraphenvironment.github.io/cred/reference/crd_zot_snapshot.md)).

Attachments must be stored locally (not just cloud-linked). If a
citation key has no attachment, the row gets `verified = NA`.
[`crd_aud_summary()`](https://newgraphenvironment.github.io/cred/reference/crd_aud_summary.md)
lists these ranked by claim count — attach the highest-impact PDFs
first.

## How matching works

For each unverified row, `cred` scores every paragraph in the source
document by the fraction of query tokens found in it:

``` R
score = tokens from paraphrase found in paragraph / total tokens in paraphrase
```

The default threshold is **0.2** — 1 in 5 query tokens must appear in
the candidate paragraph. This is deliberately permissive: a false
positive (wrong paragraph shown as `auto`) costs a few seconds of
review; a false negative (right paragraph called `no_match`) means
searching the PDF yourself.

`min_score` is exposed in every matching function:

``` r

crd_aud_verify_all("citation_audit.csv", min_score = 0.2)  # default
```

| Situation                                       | Suggested `min_score` |
|-------------------------------------------------|-----------------------|
| Generic paraphrases — many false positives      | 0.3 – 0.4             |
| Default — specific factual claims with numbers  | 0.2                   |
| Long dense sources where good matches score low | 0.1 – 0.15            |

After adjusting, re-run with `overwrite_verified = TRUE` to reprocess
machine-assigned rows without touching human-reviewed ones (`yes`, `no`,
`corrected`, `context`).

## Learn more

- [`vignette("citation-audit")`](https://newgraphenvironment.github.io/cred/articles/citation-audit.md)
  walks through the whole audit on the toy data, and how to set it up
  for a report.
- [`vignette("audit-trail")`](https://newgraphenvironment.github.io/cred/articles/audit-trail.md)
  shows how git keeps the history of a review: what changed, when, and
  in which commit.
- The
  [reference](https://newgraphenvironment.github.io/cred/reference/index.html)
  documents every function.

## Citation

``` r

citation("cred")
```

## License

MIT © New Graph Environment Ltd.
