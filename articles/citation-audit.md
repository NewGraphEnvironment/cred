# Citation Audit Workflow

## The problem

For every citation in a document you are writing (a report, paper, memo
or chapter), `cred` finds the cited source, locates the passage that
best matches the claim, and puts it beside the claim so a person can
judge whether the source supports it. Today it reads citations written
as pandoc `@citekey`s in R Markdown, including bookdown, and in numbered
Quarto chapters (pass `pattern = "^[0-9]{4}-.*\\.qmd$"`), and finds
sources through Zotero. A citation inside an HTML comment that opens and
closes on one line is not audited (one in a comment over several lines
is still read), and in Quarto a cross-reference such as `@fig-temp` is
not read as a citation.

The failure it catches is one LLM-assisted drafting introduces: the
citation is real and the prose sounds authoritative, but the cited
source does not support the specific claim made. A percentage gets
transposed, a finding from one paper gets attributed to another, or a
result gets quietly generalised.

## Workflow at a glance

    Rmd files  -->  audit CSV  -->  Zotero lookup  -->  auto-fill quotes  -->  score  -->  review

| Step | Function | What it does |
|----|----|----|
| 1 | [`crd_aud_write()`](https://newgraphenvironment.github.io/cred/reference/crd_aud_write.md) | Scan Rmd files, extract citations with paraphrase context, write CSV |
| 2 | [`crd_aud_eval_inline()`](https://newgraphenvironment.github.io/cred/reference/crd_aud_eval_inline.md) | Resolve inline R expressions so matching has real numbers |
| 3 | [`crd_aud_verify_all()`](https://newgraphenvironment.github.io/cred/reference/crd_aud_verify_all.md) | Look up Zotero attachments, search each source, fill `quote` and `verified` |
| 4 | [`crd_aud_verify_abstract()`](https://newgraphenvironment.github.io/cred/reference/crd_aud_verify_abstract.md) | For remaining NA rows, score against Zotero abstract text; check `no_match` rows against it too |
| 5 | [`crd_aud_score()`](https://newgraphenvironment.github.io/cred/reference/crd_aud_score.md) | Add `review_score` (1–6), `review_flag`, and `group_flag` for a sentence citing several sources |
| 6 | [`crd_aud_review()`](https://newgraphenvironment.github.io/cred/reference/crd_aud_review.md) | Launch interactive Shiny app for human review |

------------------------------------------------------------------------

## Walkthrough with toy data

`cred` ships toy source documents and a minimal Zotero SQLite in
`inst/extdata/`. The walkthrough below runs all steps silently, then
shows the scored results.

### Scored results

[`crd_aud_write()`](https://newgraphenvironment.github.io/cred/reference/crd_aud_write.md)
extracted 9 citation rows from 2 chapters.
[`crd_aud_verify_all()`](https://newgraphenvironment.github.io/cred/reference/crd_aud_verify_all.md)
searched each source document for the best-matching passage.
[`crd_aud_verify_abstract()`](https://newgraphenvironment.github.io/cred/reference/crd_aud_verify_abstract.md)
handled the row with no file, and checked the `no_match` row against its
source’s abstract.
[`crd_aud_score()`](https://newgraphenvironment.github.io/cred/reference/crd_aud_score.md)
assigned review priority.

**Reading the results:**

- **`auto`** (yellow) — passage found, score \>= threshold. Compare
  paraphrase vs quote — notice the wording differs but the facts match.
- **`no_match`** (green) — the Pacific Salmon Treaty row cites
  `smith2020SalmonHabitat`, a freshwater habitat paper with nothing
  about harvest allocation. This is the core failure mode `cred`
  surfaces: real key, plausible prose, wrong source. Its
  `abstract_check` is `fail`: the abstract does not fit the claim
  either. A `no_match` row whose abstract does fit scores 2, not 1,
  because the source at least covers the topic.
- **`abstract_match`** (blue) — `doe2021NoFile` has no PDF, but the
  Zotero abstract confirms the citation is in the right domain. Not as
  strong as `auto`.
- **Score 1** = most suspect (no_match, or numbers don’t appear in
  quote). **Score 4–5** = strong match. Review low scores first.
- **`group_flag`** is blank here, because each toy sentence cites one
  source. On a sentence citing several, every row says whether its
  sources `all_matched`, were `mixed` or `none_matched`. `mixed` is the
  one to read first: the claim may be credited to the wrong source among
  them. A `context` row is left out of the count.

------------------------------------------------------------------------

### Resolving inline R expressions

One of the toy rows contains inline R — the paraphrase references
variables that would normally come from data pipelines during bookdown
rendering.
[`crd_aud_eval_inline()`](https://newgraphenvironment.github.io/cred/reference/crd_aud_eval_inline.md)
(step 2) resolved these before verification ran. The raw paraphrase is
always preserved; `paraphrase_eval` has the resolved version:

    #> paraphrase:       Tagged juvenile chinook accessed floodplain side channels at `r n_sites` beaver dam sites, achieving growth rates `r growth_pct`% higher than mainstem fish [@jones2019BeaverEcology].
    #> paraphrase_eval:  Tagged juvenile chinook accessed floodplain side channels at 3 beaver dam sites, achieving growth rates 40% higher than mainstem fish [@jones2019BeaverEcology].

The call that produced this:

``` r

# In a real project these come from your data pipeline
n_sites    <- 3
growth_pct <- 40

crd_aud_eval_inline(audit_file, overwrite = TRUE)
#> Evaluated inline R in 1 row(s)
```

[`crd_aud_score()`](https://newgraphenvironment.github.io/cred/reference/crd_aud_score.md)
uses `paraphrase_eval` when available, so the numbers can be compared
against the quote. In your pipeline, source your project setup first so
the variables exist:

``` r

source("scripts/packages.R")
source("scripts/functions.R")
crd_aud_eval_inline("qa/citation_audit.csv")
```

If a variable doesn’t exist, it warns and leaves that expression as-is.
Run from the same R session where your book builds.

------------------------------------------------------------------------

### Interactive review

``` r

crd_aud_review("qa/citation_audit.csv")
```

![](review-app-table.png)

Filter by status, citation key, or section. Click any row to open the
detail panel:

![](review-app-detail.png)

The detail panel shows paraphrase and quote side by side. Click **Other
candidates** to expand alternative passages with their scores. Set
`verified` to `yes`, `no`, `corrected`, or `context`, add notes, click
**Update row**, then **Save to CSV**.

A sentence citing several sources is one claim: its rows share a
`claim_group`, sit together in the table, and the detail panel lists
every source the claim cites with its verdict and quote. The **Claim**
filter shows one claim alone.

The **By claim** switch in the top bar lists one row per claim instead,
with how many sources it cites and its group flag as the verdicts stand
now. Click a claim to see a card per source beside it: verdict, score,
page, top quote, the other candidates folded away, and its own
`verified` and `notes`. **Mark all** sets one verdict on every source at
once; **Update claim** applies each card’s own. Save rewrites a stored
`group_flag` from the saved verdicts.

If another session rewrites the CSV while the app is open (a
[`crd_aud_verify_all()`](https://newgraphenvironment.github.io/cred/reference/crd_aud_verify_all.md)
run, say), the top bar says so; **Reload CSV** reads it again, and
**Save to CSV** asks before overwriting it. Both offer **Reload and
re-apply my edits**: the file is read again and each verdict or note you
changed goes back on its row, found by section, key and sentence. An
edit the file contradicts (the row is gone, someone else changed it, or,
for a verdict, the row now quotes another passage) is kept off and
listed.

------------------------------------------------------------------------

## The verified values

| Value | Meaning | Next action |
|----|----|----|
| `auto` | Source matched above threshold | Read quote vs paraphrase; set yes/no/corrected |
| `abstract_match` | Zotero abstract matched – no full text | Judge if abstract is sufficient; set context or get PDF |
| `no_match` | Source exists, no paragraph matched | Check source manually; may be a wrong citation |
| `yes` | Reviewed and confirmed accurate | Done |
| `no` | Claim not supported by source | Fix the claim in the Rmd |
| `corrected` | Claim was wrong; you fixed it | Done |
| `context` | Source provides background, not a direct factual claim | Done |
| `NA` | No source file and no abstract in Zotero | Attach PDF to unlock |

------------------------------------------------------------------------

## Setting up your report

### Directory convention

Put the audit CSV and pipeline script in a `qa/` directory at your
report root:

    my-report/
    +-- 0100-introduction.Rmd
    +-- 0200-methods.Rmd
    +-- scripts/
    |   +-- citation_audit.R      # repeatable pipeline
    +-- qa/
        +-- citation_audit.csv     # the audit (git-tracked)

### The pipeline script

Create `scripts/citation_audit.R` – this is the one file you (or an LLM)
run every time. It handles first run vs. update automatically:

``` r

# scripts/citation_audit.R -- repeatable citation audit pipeline
library(cred)

audit_file <- "qa/citation_audit.csv"

# Citation keys are unique within one Zotero library, not across them, so
# name the library the report's bibliography comes from: "user" for My
# Library, or a group's name or groupID. Every lookup below uses it.
options(cred.zotero_library = "NewGraphEnvironment")

# Step 1 -- Extract or update citations from Rmd chapters
if (file.exists(audit_file)) {
  crd_aud_upd(audit_file)
} else {
  crd_aud_write(out_file = audit_file)
}

# Step 2 -- Resolve inline R (run from session with project variables loaded)
# source("scripts/packages.R"); source("scripts/functions.R")  # if needed
crd_aud_eval_inline(audit_file)

# Step 3 -- Auto-fill quotes from Zotero source files
crd_aud_verify_all(audit_file)

# Step 4 -- Abstract fallback for NA rows, abstract check for no_match rows
crd_aud_verify_abstract(audit_file)

# Step 5 -- Score for review priority
crd_aud_score(audit_file)

# Step 6 -- Summary
crd_aud_summary(audit_file)
```

Run the full pipeline after adding new citations or attaching new PDFs
in Zotero. Run just the quick update after editing existing text:

``` r

# Quick -- re-extract and re-score only (seconds, no Zotero lookup)
crd_aud_upd("qa/citation_audit.csv")
crd_aud_score("qa/citation_audit.csv")
```

### When to commit

The CSV is the current state of the audit and git history is its record:
commit after each pipeline run, each review session and each
[`crd_aud_upd()`](https://newgraphenvironment.github.io/cred/reference/crd_aud_upd.md),
so each step is a small diff of its own.
[`vignette("audit-trail")`](https://newgraphenvironment.github.io/cred/articles/audit-trail.md)
shows the loop, how to read what changed and when, and a pre-commit hook
that stops a newly unmatched claim from being committed.

### How `crd_aud_upd()` preserves your work

When you reword a sentence in the Rmd, the paraphrase text changes.
[`crd_aud_upd()`](https://newgraphenvironment.github.io/cred/reference/crd_aud_upd.md)
handles this in four passes:

1.  **Exact join** on `(section, citation_key, paraphrase)` – unchanged
    rows carry forward all manual columns
2.  **Sentences that shared a row** – each sentence citing a key has its
    own row, so a key cited in two sentences of a paragraph is checked
    against its source twice, once per claim. An audit written by an
    earlier cred holds one row for the pair. On its first update each
    sentence takes over that row: a `yes` carries forward to each
    sentence with its quote and page, while a `no`, `corrected` or
    `context` does not say which sentence it was about, so those rows
    are left for review and a warning names them. Notes carry forward to
    each sentence, and a machine verdict is cleared so
    [`crd_aud_verify_all()`](https://newgraphenvironment.github.io/cred/reference/crd_aud_verify_all.md)
    matches each sentence on its own
3.  **Hard-wrapped lines** – cred reads a paragraph’s lines as one
    before splitting sentences, so an Rmd wrapped at a fixed width gives
    whole sentences. An audit written by an earlier cred holds a row for
    each line a key sat on; on its first update each line is matched to
    the old row holding exactly its text, a human verdict carries
    forward only when every line matched and agrees (otherwise the row
    is left for review, with a warning naming the reviews it could not
    carry), notes carry forward, and a machine verdict is cleared so
    [`crd_aud_verify_all()`](https://newgraphenvironment.github.io/cred/reference/crd_aud_verify_all.md)
    matches the whole sentence
4.  **Fuzzy fallback** – rows still unmatched are compared by token
    similarity to existing rows with the same `(section, citation_key)`.
    If overlap \>= 0.4, manual columns (verified, quote, notes) carry
    forward to the new text. Each existing row is used once. Only single
    claims are matched this way: a row holding one sentence that cites
    the key once, and a new sentence that stands alone. A review on a
    row holding more (a paragraph that a short sentence fell back to, or
    a pair of sentences an earlier cred joined) is named for you to redo

Review scores and group flags are not carried: run
[`crd_aud_score()`](https://newgraphenvironment.github.io/cred/reference/crd_aud_score.md)
after an update. Each claim keeps its `claim_group` number.

The console reports what happened:
`94 rows (13 new/unverified, 1 fuzzy-matched)`.

### How source matching works

Both PDF/docx matching and abstract matching use the same token overlap
algorithm:

1.  Strip inline R, `@citekeys`, and markdown punctuation from
    `paraphrase`
2.  Extract word tokens (\>= 4 characters) and numeric tokens separately
    – numbers are the most discriminative signals
3.  Score each paragraph: proportion of query tokens found in the
    passage
4.  Accept the top-scoring passage if score \>= `min_score` (default
    0.2)

**What 0.2 means:** 1 in 5 query tokens must appear in the passage.
Deliberately permissive – a false positive costs seconds of review; a
false negative means searching the PDF yourself.

``` r

crd_aud_verify_all("citation_audit.csv", min_score = 0.2)       # default
crd_aud_verify_abstract("citation_audit.csv", min_score = 0.2)  # same threshold
```

Re-run with `overwrite_verified = TRUE` to reprocess machine-assigned
rows without touching human-reviewed ones.
