## Outcome

Backlog move 7, three issues in one PR. #72 measured the audit's citation regex against
pandoc's `Cite` elements on five real bookdown reports and found one disagreement: keys
inside HTML comments. The audit now hides a key only inside a comment that opens and closes
on one line, and reads the key in a comment spread over several lines. #73: in a `.qmd`,
Quarto's 21 cross-reference types (from Quarto 1.4.553's `valid_ref_types()`, matched in
any case) are no longer read as citations, and Quarto chapters order and name by their
number. #74: `?crd_store_connect` points to `crd_store_push()`.

What was learned is in the code-check record. The plan first masked comments as pandoc
reads them, and eight review rounds found one gap after another, all from one mechanism: a
regex over flat text standing in for pandoc's parse tree. Mirroring pandoc's containers
with the paragraph splitter's line classes (round 3) misread blocks both ways (round 4). A
block-comment rule (round 4) masked citations inside blocks pandoc reads word for word
(round 5). The design that held is to fail loud: hide only where every block agrees, and
read the rest, so a wrong guess costs a row to review rather than a citation dropped
unseen. That also answers the owner's question at the gate ("are we going to have silent
failures?"). The oracle test (110 cases: 64 agree, 32 loud, 14 silent) and the research
note keep the remaining differences visible. See
[research/citation-extraction.md](../../../research/citation-extraction.md).

## Measurement

`data-raw/citation_compare-pandoc.R` over five bookdown reports, 106 chapter files, pandoc
3.9.0.2: before #72 the regex read 778 keys and pandoc 774, the 4 extra all inside
one-line HTML comments (2 keys, each in 2 files); after, 774 and 774, re-run after every
change to the rule. No other form differed in real text. Quarto's list as first written
(the issue's and the plan's) had `alg`, which 1.4.553 does not know, and lacked `prf`.

## Evidence

The comparison script is `data-raw/citation_compare-pandoc.R` (it prints keys and counts,
never report names); review rounds in `review-round*.md`, the enumeration that ended the
loop in `review-enumeration.md`, the verdict in `review-verdict.md`.

Closed by: the pull request for branch 77-backlog-move-7-citation-extraction-and-s
