# Keeping the Audit Trail in Git

## Why keep the audit in git?

The audit CSV holds the current state of every citation check: which
passage matched, what a reviewer decided, and their notes. It holds no
history. Commit the CSV after each step and git becomes that history:
the log says when each claim was checked and decided, and a diff between
two commits says exactly what changed. Nothing in `cred` records this
for you, so the habit is the audit trail.

## The commit loop

Each pass through the audit is a small commit of its own:

1.  **Review** rows in
    [`crd_aud_review()`](https://newgraphenvironment.github.io/cred/reference/crd_aud_review.md).
    **Update row** changes the row in the app only; **Save to CSV**
    writes every updated row to disk. Nothing reaches the CSV, or git,
    until you save.
2.  **Commit** the CSV, with a message saying what the session decided:
    `qa: review 12 auto rows, 3 corrected`.
3.  **Re-verify** when new PDFs are attached in Zotero:
    [`crd_aud_verify_all()`](https://newgraphenvironment.github.io/cred/reference/crd_aud_verify_all.md)
    fills only rows not yet checked, and never touches a row a person
    has decided (`yes`, `no`, `corrected`, `context`).
4.  **Commit** again: `qa: verify new attachments`.
5.  After editing the report, run
    [`crd_aud_upd()`](https://newgraphenvironment.github.io/cred/reference/crd_aud_upd.md)
    and commit its result on its own, so the rows it added or carried
    forward are one diff.

A step that is its own commit can be read, and undone, on its own. A
commit that mixes a review session with a re-verification cannot be read
as either.

## A worked example

The example below builds a report repository in a temporary directory,
runs the audit on the toy sources that ship with `cred`, and commits
each step.

``` r

library(cred)

repo <- tempfile("report_")
dir.create(file.path(repo, "qa"), recursive = TRUE)
git <- function(...) {
  system2("git", c("-C", shQuote(repo), ...), stdout = TRUE, stderr = TRUE)
}
invisible(git("init", "-q"))
invisible(git("config", "user.name", shQuote("A Reviewer")))
invisible(git("config", "user.email", "reviewer@example.org"))

writeLines(c(
  "# Habitat Quality {#habitat}",
  "",
  "Of 1,200 road-stream crossings assessed in the study area, 38% were identified as full or partial barriers to adult chinook migration [@smith2020SalmonHabitat].",
  "",
  "The Pacific Salmon Treaty allocates harvest between Canada and the United States based on abundance indicators [@smith2020SalmonHabitat].",
  "",
  "Stream temperature is a primary control on where juvenile salmon can rear during low-flow periods [@doe2021NoFile]."
), file.path(repo, "0100-habitat.Rmd"))
```

The first commit is the audit as the machine left it:

``` r

audit <- file.path(repo, "qa", "citation_audit.csv")
zotero <- system.file("extdata", package = "cred")

crd_aud_write(rmd_dir = repo, out_file = audit)
crd_aud_verify_all(audit, zotero_dir = zotero, library = "user")
crd_aud_verify_abstract(audit, zotero_dir = zotero, library = "user")

invisible(git("add", "."))
invisible(git("commit", "-q", "-m", shQuote("qa: first citation audit")))
```

A reviewer then reads each row in the app and saves. Here the save is
done directly, as **Save to CSV** would: the crossings claim is
confirmed, and the treaty claim is marked unsupported with a note.

``` r

d <- readr::read_csv(audit, show_col_types = FALSE)
treaty <- grepl("Treaty", d$paraphrase)
d$verified[grepl("crossings", d$paraphrase)] <- "yes"
d$verified[treaty] <- "no"
d$notes[treaty] <- "Source is about freshwater habitat; find a harvest reference"
readr::write_csv(d, audit, na = "")

invisible(git("commit", "-q", "-am", shQuote("qa: review habitat chapter, 1 unsupported")))
```

### What changed between two commits?

The log, limited to the CSV, is the history of the audit:

``` r

git("log", "--format=%s", "--", "qa/citation_audit.csv")
#> [1] "qa: review habitat chapter, 1 unsupported"
#> [2] "qa: first citation audit"
```

A line-by-line `git diff` of the CSV is hard to read, because each row
is a long line, or several where a quote or a note holds a line break,
and also carries the candidate passages. Reading both versions and
comparing them by row says the same thing plainly:

``` r

audit_at <- function(ref) {
  readr::read_csv(I(git("show", paste0(ref, ":qa/citation_audit.csv"))),
                  show_col_types = FALSE)
}
before <- audit_at("HEAD~1")
after  <- audit_at("HEAD")
changed <- which(before$verified != after$verified |
                   is.na(before$verified) != is.na(after$verified))
data.frame(
  citation_key = after$citation_key[changed],
  claim        = substr(after$paraphrase[changed], 1, 50),
  before       = before$verified[changed],
  after        = after$verified[changed]
)
#>             citation_key                                              claim
#> 1 smith2020SalmonHabitat Of 1,200 road-stream crossings assessed in the stu
#> 2 smith2020SalmonHabitat The Pacific Salmon Treaty allocates harvest betwee
#>     before after
#> 1     auto   yes
#> 2 no_match    no
```

The two versions line up row for row here because only verdicts changed.
After
[`crd_aud_upd()`](https://newgraphenvironment.github.io/cred/reference/crd_aud_upd.md)
adds or removes rows, join them on `section`, `citation_key` and
`paraphrase` instead.

### When did a claim’s verdict change?

`git log -G` lists the commits whose diff touches a line matching a
pattern. The audit writes a row’s section, citation key and verdict
first, on the row’s first line, so the citation key finds each commit
that changed a verdict of a row citing it:

``` r

git("log", shQuote("--format=%h %ad %s"), "--date=short", "-G", "smith2020SalmonHabitat",
    "--", "qa/citation_audit.csv")
#> [1] "7cf5d67 2026-11-30 qa: review habitat chapter, 1 unsupported"
#> [2] "5939c09 2026-11-30 qa: first citation audit"
```

A change to only a quote or the candidate passages can sit on a later
line of its row, which this does not list.

Use `-G`, not `-S`: `-S` lists only the commits where the number of
times the key appears changed, which are the commits that added or
removed its rows, not the ones that decided them. `git show <commit>`
then shows what that commit did, and `git blame qa/citation_audit.csv`
names the commit that last changed each line.

## Keeping diffs readable

### The first verification is one large diff

[`crd_aud_verify_all()`](https://newgraphenvironment.github.io/cred/reference/crd_aud_verify_all.md)
stores the three best candidate passages for every row as JSON in
`candidate_quotes`, so the first run on a report changes every row it
checks, by hundreds of characters each. Commit that run alone, before
any review, so the commits that record people’s decisions stay small.
The audit’s columns are written in a fixed order, with the columns
people edit first and the long text and JSON last, so a later diff of a
verdict shows the change near the start of its line.

### Re-verifying everything is a deliberate step

By default
[`crd_aud_verify_all()`](https://newgraphenvironment.github.io/cred/reference/crd_aud_verify_all.md)
fills only rows no one has checked. With `overwrite_verified = TRUE` it
fills every machine-checked row again (`auto`, `no_match`,
`abstract_match`), which can change every quote and candidate list in
the file. Do it when the match itself should change, for example after
changing `min_score`, and commit it alone with a message that says why:
`qa: re-verify at min_score = 0.3`. Rows a person decided are never
refilled, with or without it.

## When an update cannot carry a review

After the report is edited,
[`crd_aud_upd()`](https://newgraphenvironment.github.io/cred/reference/crd_aud_upd.md)
adds rows for new citations and carries each review to the row it
belongs to. A row whose section, key and sentence are unchanged keeps
everything. A reworded sentence takes its old review by token similarity
when the old row and the new sentence are each a single claim. A review
it cannot carry is left behind, and its warnings name reviews to redo,
by the rule
[`?crd_aud_upd`](https://newgraphenvironment.github.io/cred/reference/crd_aud_upd.md)
states.

The commit before the update still holds every one of those reviews. To
see what a review said, read the CSV as it was before the update:

``` r

readr::read_csv(I(system2("git", c("show", "HEAD:qa/citation_audit.csv"), stdout = TRUE)))
```

This is why the update gets a commit of its own: the warnings name
reviews to redo, and the commit before it holds every review the audit
had.

## Stopping an unmatched claim at commit

[`crd_hook_install()`](https://newgraphenvironment.github.io/cred/reference/crd_hook_install.md)
adds a git pre-commit hook to a report repository, so the check runs on
every commit without anyone remembering it:

``` r

crd_hook_install()   # in the report repository; the audit is qa/citation_audit.csv
```

On each commit the hook does two things:

- **When a chapter file is staged**, it runs
  [`crd_aud_upd()`](https://newgraphenvironment.github.io/cred/reference/crd_aud_upd.md)
  on the audit, so new citations get rows, and leaves the updated CSV
  unstaged, to read with `git diff` and stage. If the CSV already has
  changes you have not staged (a review saved from the app, say), it
  does not touch it and says so, since an update that could not place
  one of those reviews would lose it.
- **It stops the commit** if the staged CSV holds a row that is
  `no_match` now and was not `no_match` in the last commit: a claim no
  passage in its source matched. It prints each one, and how to clear
  it: review it in
  [`crd_aud_review()`](https://newgraphenvironment.github.io/cred/reference/crd_aud_review.md),
  fix the claim if it is wrong, and set `yes`, `no`, `corrected` or
  `context`. A `no_match` row already committed does not block, so an
  audit with old unreviewed rows can still be committed.

Each commit prints a line such as
`cred audit: 4 unverified | 0 new no_match`, counting the staged CSV.

Two steps in this vignette interact with it. Re-verifying with
`overwrite_verified = TRUE` can turn an `auto` row into `no_match`,
which the hook then stops until it is reviewed. And when the hook
updates the CSV while the review app has it open, the app says the file
changed on disk: **Reload CSV** before saving.
[`?crd_hook_install`](https://newgraphenvironment.github.io/cred/reference/crd_hook_install.md)
lists what the hook does not do, and the one line to add to a hook you
already have.
