# Where a PDF page starts in a store's text

**Verified:** 2026-11-29 · **Issues:** #56 (spawned from move 3, #60) · **Produced by:**
`data-raw/measure_page_starts.R` (25 PDFs sampled with seed 56 from one Zotero library's
`storage/`), the same aligner over three books of 355 to 599 pages, and
`tests/testthat/test-store-pages.R`, and one store built from four real PDFs; ragnar 0.4.0, pdftools 3.9.1, stringr's ICU regex.

## What a store can hold

A store keeps each document as one text and its chunks as character ranges in it (`start`,
`end`, 1-based code points; ragnar refuses a chunk whose text differs from that range). The
markdown reader (`ragnar::read_as_markdown()`, markitdown) converts a whole PDF at once and keeps
no page break: no form feed in any document's text. So a page is known only if its start is
recorded at ingest. `cred_pages (origin_id, page, start)` holds one row per PDF page, and
`crd_search()` turns a passage's range into `page` and `page_end`.

`ragnar::MarkdownDocument()` normalises the text it is given: it splits on every kind of line
break (CRLF, CR, form feed) and trims each line's right end. A PDF read with pdftools (the
fallback when markitdown fails) is therefore not the pasted pages byte for byte, and the starts
are summed from each page normalised on its own, then checked against the stored text.

## How a page is located

For each page pdftools reads, an 8-word window that begins within the page's first 30 words and
occurs exactly once in the document marks where the page starts. The first 30 words allow for a
running head, which repeats on every page and so never anchors one alone; a window that runs from
inside the head into the page's own words does. Pages located out of order (a phrase repeated, a
two-column page read in another order) are dropped by keeping the longest increasing run. A page
not located is `NA`: the range a search reports widens to hold it, and no passage is put on the
wrong page. The residual error is a passage on a page's first few words (at most 30, usually a
running head or page number), which can read as the page before.

## How often it works

**Markdown-read PDFs, a sample of 25** (891 pages, 5 to 88 pages each): 790 pages located, 88.7%.
Median share per PDF 93.2%; lowest 50% (an 8-page PDF), then 72.7%. No sampled PDF fell back
to pdftools.

**Books:** 92.1% of 355 pages, 86.0% of 486, 65.4% of 599.

The plan's go/no-go was a median share over 50% on markdown-read PDFs; 93.2% passed it, so
PDFs are still chunked from the markdown reader's text and pages are located in it.

**Hand check**, 10 located starts in the 355-page book, sampled with seed 2. A start was taken as
right when the stored text just before it is the end of the previous PDF page. Nine showed page
p-1's last six words within 4 to 12 words before the start (the running head and page number
between). The tenth, page 289, follows a page ending in a table, which markitdown wrote as a
markdown table and pdftools as letter-spaced text, so the six-word probe could not match. Read by
eye, the stored text just before its start is that table's last row and the page number of p-1.
Ten of ten at their page.

**A real store**, built on 2026-11-29 from four PDFs of one group library (66 pages) with the
markdown reader and Ollama: 45 pages located (68 %). Nine search hits were checked by finding
the page that holds each hit's own early words in the pdftools text: all nine lay inside their
`page` to `page_end`, and in all nine `page` was that page. `crd_store_check()` read all four
documents `ok`.

**Cost:** 0.17 s to locate 355 pages in a 657,000-character document. The first version
tokenised with `gregexpr(perl = TRUE)` and `regmatches()`, which took 30 s each on that text;
stringr's ICU regex gives the same positions (checked on the first 60,000 characters) in 0.09 s.
`prepare` reads each PDF with pdftools as well as the markdown reader to get its pages.
