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
inside the head into the page's own words does. Pages located out of order (a phrase repeated)
are dropped by keeping the longest increasing run.

**Each start is then checked against the stored text.** Words are counted in pdftools' order,
and pdftools prints a two-column page line by line, left and right side by side, where the
markdown reader writes the left column and then the right. When a page's left-column lines hold
fewer than 8 words, every early window crosses the gutter and matches nothing, and the first
unique window is at the top of the right column: "within 30 words" by pdftools, a whole column
into the page in the stored text, and still in order, so the increasing run keeps it
(code-check round 2, reproduced on synthetic two-column pages: every start 906 characters late).
So each page's last words are located the same way (a window ending within its last 30 words),
and a start is kept only where it follows the previous page's located end within 30 words of
the stored text. A page too short to anchor (a figure, a blank page) is walked past to the page
before it, with no more words allowed: an allowance counted from pdftools' text let a page's own
words through where the reader had dropped the short page (code-check round 3).

A page not located is `NA`, and widens the range a search reports. The only words a search can
put on the wrong page are the few between one page's located end and the next page's located
start (at most 30: a footer, a page number, a running head), which read as the earlier page.

## How often it works

**Markdown-read PDFs, a sample of 25** (891 pages, 5 to 88 pages each): 734 pages located,
82.4%. Median share per PDF 82.7%; lowest 36.4% (an 11-page PDF) and 37.5% (8 pages), then
64.3%. No sampled PDF fell back to pdftools. Before the check above, the same sample located
790 (88.7%): the 56 pages the check drops are starts it could not vouch for.

**Books:** 89.3% of 355 pages, 62.6% of 486, 60.9% of 599 (before the check: 92.1, 86.0, 65.4).

The plan's go/no-go was a median share over 50% on markdown-read PDFs; 82.7% passed it, so
PDFs are still chunked from the markdown reader's text and pages are located in it.

**Hand check**, 10 located starts in the 355-page book, sampled with seed 2. A start was taken as
right when the stored text just before it is the end of the previous PDF page. All ten showed
page p-1's last six words within 4 to 18 words before the start (the running head and page
number between). An earlier sample, before the check, found nine so and the tenth after a page
ending in a table that markitdown and pdftools wrote differently, its start right by eye.

**A real store**, built on 2026-11-29 from four PDFs of one group library (66 pages) with the
markdown reader and Ollama: 43 pages located (65 %). Nine search hits were checked by finding
the page that holds each hit's own early words in the pdftools text: all nine lay inside their
`page` to `page_end`, and in all nine `page` was that page. `crd_store_check()` read all four
documents `ok`.

**Cost:** 0.23 s to locate 355 pages (start and end windows) in a 657,000-character document. The first version
tokenised with `gregexpr(perl = TRUE)` and `regmatches()`, which took 30 s each on that text;
stringr's ICU regex gives the same positions (checked on the first 60,000 characters) in 0.09 s.
`prepare` reads each PDF with pdftools as well as the markdown reader to get its pages.
