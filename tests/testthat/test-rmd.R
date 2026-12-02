test_that("crd_chnk_strip blanks code chunk lines", {
  lines <- c("prose", "```r", "@key inside chunk", "```", "more prose")
  result <- crd_chnk_strip(lines)
  expect_equal(result, c("prose", "", "", "", "more prose"))
})

test_that("crd_chnk_strip handles consecutive chunks", {
  lines <- c("```r", "x <- 1", "```", "text", "```", "y <- 2", "```")
  result <- crd_chnk_strip(lines)
  expect_equal(result[4L], "text")
  expect_equal(result[c(1L, 2L, 3L, 5L, 6L, 7L)], rep("", 6L))
})

test_that("crd_chnk_strip returns unchanged when no chunks", {
  lines <- c("line one", "line two @key here")
  expect_equal(crd_chnk_strip(lines), lines)
})

test_that("crd_chnk_strip type checks", {
  expect_error(crd_chnk_strip(1:3))
})

test_that("crd_cit_ext_rmd extracts keys from a temp Rmd", {
  tmp <- tempfile(fileext = ".Rmd")
  writeLines(c(
    "# Chapter",
    "@smith2020 documented that flows were reduced.",
    "Temperatures were high [@jones2021; @brown2022]."
  ), tmp)
  result <- crd_cit_ext_rmd(tmp)
  expect_s3_class(result, "tbl_df")
  expect_true("smith2020" %in% result$citation_key)
  expect_true("jones2021" %in% result$citation_key)
  expect_true("brown2022" %in% result$citation_key)
  unlink(tmp)
})

test_that("crd_cit_ext_rmd ignores keys inside code chunks", {
  tmp <- tempfile(fileext = ".Rmd")
  writeLines(c(
    "```r",
    "# @fakecitation inside chunk",
    "```",
    "@smith2020 documented the effect."
  ), tmp)
  result <- crd_cit_ext_rmd(tmp)
  expect_false("fakecitation" %in% result$citation_key)
  expect_true("smith2020" %in% result$citation_key)
  unlink(tmp)
})

test_that("crd_cit_ext_rmd strips trailing punctuation from keys", {
  tmp <- tempfile(fileext = ".Rmd")
  writeLines("See @smith2020.", tmp)
  result <- crd_cit_ext_rmd(tmp)
  expect_equal(result$citation_key, "smith2020")
  unlink(tmp)
})

test_that("crd_cit_ext_rmd returns empty tibble for file with no citations", {
  tmp <- tempfile(fileext = ".Rmd")
  writeLines("No citations here.", tmp)
  result <- crd_cit_ext_rmd(tmp)
  expect_equal(nrow(result), 0L)
  unlink(tmp)
})

# --- hard-wrapped paragraphs (#36) -------------------------------------------

write_tmp_rmd <- function(lines) {
  tmp <- tempfile(fileext = ".Rmd")
  writeLines(lines, tmp)
  tmp
}

test_that("crd_cit_ext_rmd returns the whole sentence from a hard-wrapped paragraph", {
  tmp <- write_tmp_rmd(c(
    "The one-standard-error rule picks the simplest model within one",
    "standard error of the best cross-validated models [@hastie2009Elements; @breiman1984Classification].",
    "It is a convention",
    "fixed before the run, not a line below which rules are",
    "wrong [@efron2016Computer]."
  ))
  on.exit(unlink(tmp))
  result <- crd_cit_ext_rmd(tmp)
  first <- paste(
    "The one-standard-error rule picks the simplest model within one",
    "standard error of the best cross-validated models",
    "[@hastie2009Elements; @breiman1984Classification]"
  )
  expect_equal(result$paraphrase[result$citation_key == "hastie2009Elements"], first)
  expect_equal(result$paraphrase[result$citation_key == "breiman1984Classification"], first)
  expect_equal(
    result$paraphrase[result$citation_key == "efron2016Computer"],
    paste(
      "It is a convention fixed before the run, not a line below which rules are",
      "wrong [@efron2016Computer]."
    )
  )
})

test_that("crd_cit_ext_rmd reports the line each key sits on", {
  tmp <- write_tmp_rmd(c(
    "# Heading",
    "",
    "A first sentence that runs over",
    "two lines [@smith2020SalmonHabitat]. A second sentence cites",
    "another source [@jones2019BeaverEcology]."
  ))
  on.exit(unlink(tmp))
  result <- crd_cit_ext_rmd(tmp)
  expect_equal(result$line_num[result$citation_key == "smith2020SalmonHabitat"], 4L)
  expect_equal(result$line_num[result$citation_key == "jones2019BeaverEcology"], 5L)
})

test_that("crd_cit_ext_rmd does not join block elements to their neighbours", {
  # Pandoc needs a blank line before a list, quote or table, but not after a
  # heading, and list items follow one another directly.
  tmp <- write_tmp_rmd(c(
    "# A heading about habitat @headingkey2020",
    "Prose under the heading that has no blank line before it [@smith2020SalmonHabitat].",
    "",
    "- a list item citing one source [@jones2019BeaverEcology]",
    "- a second list item citing another [@doe2021NoFile]",
    "",
    "| col | ref |",
    "| a | @tablekey2020 |",
    "",
    "> A quoted sentence from elsewhere [@quotekey2020].",
    "",
    "1. A numbered item [@numberkey2020]"
  ))
  on.exit(unlink(tmp))
  result <- crd_cit_ext_rmd(tmp)
  para <- function(k) result$paraphrase[result$citation_key == k]
  expect_false(grepl("Prose", para("headingkey2020")))
  expect_false(grepl("heading about", para("smith2020SalmonHabitat")))
  expect_false(grepl("list item", para("smith2020SalmonHabitat")))
  expect_false(grepl("second list item", para("jones2019BeaverEcology")))
  expect_false(grepl("first|one source", para("doe2021NoFile")))
  expect_false(grepl("second list item", para("tablekey2020")))
  expect_false(grepl("col", para("quotekey2020")))
  expect_false(grepl("quoted", para("numberkey2020")))
})

test_that("crd_cit_ext_rmd treats a code chunk as a paragraph break", {
  tmp <- write_tmp_rmd(c(
    "Text before the chunk that cites a source [@smith2020SalmonHabitat].",
    "```{r}",
    "x <- 1",
    "```",
    "Text after the chunk that cites another [@jones2019BeaverEcology]."
  ))
  on.exit(unlink(tmp))
  result <- crd_cit_ext_rmd(tmp)
  expect_false(grepl("after", result$paraphrase[result$citation_key == "smith2020SalmonHabitat"]))
  expect_false(grepl("before", result$paraphrase[result$citation_key == "jones2019BeaverEcology"]))
})

test_that("hard-wrapped and one-line-per-paragraph chapters give the same audit", {
  wrapped <- c(
    "# Habitat", "",
    "Agriculture is a primary driver of degraded spawning gravel",
    "quality [@smith2020SalmonHabitat; @jones2019BeaverEcology]. Beaver",
    "dams moderate summer temperatures in small streams",
    "[@jones2019BeaverEcology].", "",
    "- A list item that wraps onto",
    "  a second line [@doe2021NoFile]"
  )
  flat <- c(
    "# Habitat", "",
    paste("Agriculture is a primary driver of degraded spawning gravel",
          "quality [@smith2020SalmonHabitat; @jones2019BeaverEcology]. Beaver",
          "dams moderate summer temperatures in small streams",
          "[@jones2019BeaverEcology]."), "",
    "- A list item that wraps onto a second line [@doe2021NoFile]"
  )
  # The bracket lists the twice-cited key first, so a loop over keys and then
  # sentences would order the two layouts differently
  wrapped <- c(wrapped, "",
    "Riparian cover shades the channel and lowers peak summer",
    "temperatures [@jones2019BeaverEcology; @smith2020SalmonHabitat]. Ponds",
    "also store sediment that would otherwise reach spawning",
    "beds [@jones2019BeaverEcology].")
  flat <- c(flat, "",
    paste("Riparian cover shades the channel and lowers peak summer",
          "temperatures [@jones2019BeaverEcology; @smith2020SalmonHabitat]. Ponds",
          "also store sediment that would otherwise reach spawning",
          "beds [@jones2019BeaverEcology]."))
  dir_w <- tempfile("w_")
  dir_f <- tempfile("f_")
  dir.create(dir_w)
  dir.create(dir_f)
  on.exit(unlink(c(dir_w, dir_f), recursive = TRUE))
  writeLines(wrapped, file.path(dir_w, "0100-habitat.Rmd"))
  writeLines(flat, file.path(dir_f, "0100-habitat.Rmd"))
  w <- suppressMessages(crd_aud_write(dir_w, out_file = tempfile(fileext = ".csv")))
  f <- suppressMessages(crd_aud_write(dir_f, out_file = tempfile(fileext = ".csv")))
  expect_equal(w, f)
})

test_that("a key cited in two sentences of one paragraph gets a row for each, at its own line", {
  tmp <- write_tmp_rmd(c(
    "Beaver dams raise water tables in small valleys [@jones2019BeaverEcology].",
    "Sediment settles behind them over several",
    "seasons [@jones2019BeaverEcology]."
  ))
  on.exit(unlink(tmp))
  res <- crd_cit_ext_rmd(tmp)
  expect_equal(nrow(res), 2L)
  expect_equal(res$line_num, c(1L, 3L))
  expect_equal(res$paraphrase, c(
    "Beaver dams raise water tables in small valleys [@jones2019BeaverEcology]",
    "Sediment settles behind them over several seasons [@jones2019BeaverEcology]."
  ))
})

# --- one row per sentence and key (#65) --------------------------------------

test_that("rows come in sentence order, then by each key's place in the sentence", {
  tmp <- write_tmp_rmd(paste(
    "Beaver dams raise water tables in small valleys [@aaaa2019Key; @bbbb2020Key].",
    "Sediment settles behind them over several seasons [@aaaa2019Key]."
  ))
  on.exit(unlink(tmp))
  res <- crd_cit_ext_rmd(tmp)
  expect_equal(res$citation_key, c("aaaa2019Key", "bbbb2020Key", "aaaa2019Key"))
  expect_equal(res$paraphrase[1], res$paraphrase[2])
  expect_match(res$paraphrase[3], "^Sediment settles")
})

test_that("two narrative sentences citing one key give two rows", {
  tmp <- write_tmp_rmd(paste(
    "@smith2020Xxxx documented that beaver dams reduce summer stream temperatures.",
    "@smith2020Xxxx also found that sediment settles behind the dams."
  ))
  on.exit(unlink(tmp))
  res <- crd_cit_ext_rmd(tmp)
  expect_equal(nrow(res), 2L)
  expect_match(res$paraphrase[1], "documented")
  expect_no_match(res$paraphrase[1], "also found")
  expect_match(res$paraphrase[2], "also found")
})

test_that("a sentence too short or starting lower-case gives its paragraph, one row per key", {
  para <- paste(
    "Beaver dams raise water tables in small valleys over many years.",
    "See [@aaaa2019Key; @bbbb2020Key]. Also [@aaaa2019Key]."
  )
  tmp <- write_tmp_rmd(para)
  on.exit(unlink(tmp))
  res <- crd_cit_ext_rmd(tmp)
  # Both short sentences of aaaa2019Key fall back to the paragraph: one row
  expect_equal(res$citation_key, c("aaaa2019Key", "bbbb2020Key"))
  expect_equal(res$paraphrase, rep(para, 2L))
  hidden <- .cit_ext_rmd(tmp)
  expect_equal(hidden$fell_back, c(TRUE, TRUE))

  lower <- "Rearing success was low; stream temperatures exceeded tolerance [@aaaa2019Key]."
  tmp2 <- write_tmp_rmd(lower)
  on.exit(unlink(tmp2), add = TRUE)
  expect_equal(crd_cit_ext_rmd(tmp2)$paraphrase, lower)
})

test_that("a key read inside a longer one keeps its own sentence, and its old joined text", {
  para <- paste(
    "Spawner counts declined by half across the lower basin [@smith2020].",
    "Supplementary tables give the counts for each reach [@smith2020-suppl]."
  )
  tmp <- write_tmp_rmd(para)
  on.exit(unlink(tmp))
  res <- .cit_ext_rmd(tmp)
  s <- res[res$citation_key == "smith2020", ]
  expect_equal(nrow(s), 1L)
  expect_equal(s$paraphrase, "Spawner counts declined by half across the lower basin [@smith2020]")
  # What cred wrote before #65: crd_sent_ext_key() reads both sentences as citing it
  expect_equal(s$wider_paraphrase[[1]], crd_sent_ext_key(para, "smith2020"))
  expect_match(s$wider_paraphrase[[1]], "Supplementary")
})

test_that("a key cited in one sentence keeps the paraphrase crd_sent_ext_key() gives", {
  chapter <- c(
    "# Habitat Quality {#habitat}", "",
    "Egg-to-fry survival dropped by 62% in reaches where spawning gravel embeddedness was above 25%, driven largely by fine sediment from road crossings [@smith2020SalmonHabitat].",
    "",
    "Of 1,200 road-stream crossings assessed in the study area, 38% were identified as full or partial barriers to adult chinook migration [@smith2020SalmonHabitat].",
    "",
    "Stream temperature is a primary control on where juvenile salmon can rear during low-flow periods [@doe2021NoFile].",
    "",
    "Juvenile salmonid densities were 3.4 times greater in beaver ponds compared to free-flowing reaches based on electrofishing surveys [@jones2019BeaverEcology].",
    "",
    "Tagged juvenile chinook accessed floodplain side channels at `r n_sites` beaver dam sites, achieving growth rates `r growth_pct`% higher than mainstem fish [@jones2019BeaverEcology].",
    "",
    "The one-standard-error rule picks the simplest model within one",
    "standard error of the best cross-validated models [@hastie2009Elements; @breiman1984Classification].",
    "It is a convention fixed before the run, not a line below which rules are",
    "wrong [@efron2016Computer]. Sediment loading increased after the road was built in the",
    "upper basin. Spawning gravel quality declined in the years that",
    "followed [@smith2020SalmonHabitat]. See [@efron2016Computer].",
    "",
    "- a list item citing one source in the lower reaches [@doe2021NoFile]"
  )
  tmp <- write_tmp_rmd(chapter)
  on.exit(unlink(tmp))
  res <- crd_cit_ext_rmd(tmp)
  paras <- .rmd_paragraphs(.yaml_strip(crd_chnk_strip(chapter)))
  n <- 0L
  for (p in paras) {
    for (k in unique(res$citation_key)) {
      fr <- .sent_frags(p$text)
      if (sum(.sent_cites(fr$frag, k) > 0L) != 1L) next
      expected <- crd_sent_ext_key(p$text, k)
      expect_true(expected %in% res$paraphrase[res$citation_key == k], info = k)
      n <- n + 1L
    }
  }
  expect_gt(n, 8L)
})

test_that("the hidden columns stay out of what crd_cit_ext_rmd() and crd_aud_write() return", {
  tmp <- write_tmp_rmd(c(
    "Beaver dams raise water tables in small valleys [@jones2019BeaverEcology].",
    "Sediment settles behind them over several seasons [@jones2019BeaverEcology]."
  ))
  on.exit(unlink(tmp))
  expect_equal(names(crd_cit_ext_rmd(tmp)), c("line_num", "citation_key", "paraphrase"))

  dir <- tempfile("rmd_")
  dir.create(dir)
  out <- tempfile(fileext = ".csv")
  on.exit(unlink(c(dir, out), recursive = TRUE), add = TRUE)
  file.copy(tmp, file.path(dir, "0100-intro.Rmd"))
  suppressMessages(crd_aud_write(dir, out_file = out))
  cols <- names(readr::read_csv(out, show_col_types = FALSE))
  expect_false(any(startsWith(cols, ".")))
  expect_false(any(cols %in% c("legacy_paraphrase", "wider_paraphrase", "fell_back", "n_cite",
                               "sentence", "legacy", "wider")))
})

test_that("a quoted paragraph is joined without its markers", {
  tmp <- write_tmp_rmd(c(
    "Prose before the quote.", "",
    "> Gravel quality declined sharply in the lower reaches",
    "> after the road was built [@smith2020SalmonHabitat]."
  ))
  on.exit(unlink(tmp))
  res <- crd_cit_ext_rmd(tmp)
  expect_equal(res$paraphrase,
    "Gravel quality declined sharply in the lower reaches after the road was built [@smith2020SalmonHabitat].")
  expect_equal(res$line_num, 4L)
})

test_that("YAML front matter is not read as prose", {
  tmp <- write_tmp_rmd(c(
    "---", "title: Habitat", "author: someone@newgraphexample.com", "---", "",
    "Beaver dams raise water tables in small valleys [@jones2019BeaverEcology]."
  ))
  on.exit(unlink(tmp))
  res <- crd_cit_ext_rmd(tmp)
  expect_equal(res$citation_key, "jones2019BeaverEcology")
})

test_that("a marker-like start inside a wrapped paragraph does not split it", {
  tmp <- write_tmp_rmd(c(
    "Spawner counts declined by half [@smith2020SalmonHabitat] by",
    "2019. Later surveys were not comparable.",
    "",
    "Beaver dams were common at the surveyed sites (n =",
    "12) and raised water tables [@jones2019BeaverEcology].",
    "",
    "Turbidity readings exceeded",
    "> 5 NTU on few days [@doe2021NoFile].",
    "",
    "The heading convention is",
    "# a comment, not a heading [@headingkey2020]."
  ))
  on.exit(unlink(tmp))
  res <- crd_cit_ext_rmd(tmp)
  para <- function(k) res$paraphrase[res$citation_key == k]
  expect_match(para("smith2020SalmonHabitat"), "by 2019", fixed = TRUE)
  expect_equal(para("jones2019BeaverEcology"),
    "Beaver dams were common at the surveyed sites (n = 12) and raised water tables [@jones2019BeaverEcology].")
  expect_equal(para("doe2021NoFile"), "Turbidity readings exceeded > 5 NTU on few days [@doe2021NoFile].")
  expect_match(para("headingkey2020"), "^The heading convention is # a comment")
})

test_that("a fenced div's fences end the paragraph inside them", {
  tmp <- write_tmp_rmd(c(
    "::: {.rmdnote}",
    "Beaver dams raise water tables in small valleys [@jones2019BeaverEcology].",
    ":::",
    "Sediment settles behind them over several seasons [@smith2020SalmonHabitat]."
  ))
  on.exit(unlink(tmp))
  res <- crd_cit_ext_rmd(tmp)
  expect_equal(res$paraphrase[res$citation_key == "jones2019BeaverEcology"],
    "Beaver dams raise water tables in small valleys [@jones2019BeaverEcology].")
  expect_equal(res$paraphrase[res$citation_key == "smith2020SalmonHabitat"],
    "Sediment settles behind them over several seasons [@smith2020SalmonHabitat].")
})

test_that("a bare `>` line separates two quoted paragraphs", {
  tmp <- write_tmp_rmd(c(
    "> Habitat loss drove the decline",
    ">",
    "> Fry counts fell sharply in every surveyed reach [@smith2020SalmonHabitat]."
  ))
  on.exit(unlink(tmp))
  res <- crd_cit_ext_rmd(tmp)
  expect_equal(res$paraphrase,
    "Fry counts fell sharply in every surveyed reach [@smith2020SalmonHabitat].")
  expect_equal(res$line_num, 3L)
})

# HTML comments (#72): pandoc renders nothing inside `<!-- ... -->`, so a key
# there is not a citation the reader sees.

test_that("a key inside a one-line HTML comment gives no row", {
  tmp <- write_tmp_rmd(c(
    "<!-- Fry counts fell in every reach [@smith2020SalmonHabitat]. -->",
    "",
    "Beaver dams raise water tables in small valleys [@jones2019BeaverEcology]."
  ))
  on.exit(unlink(tmp))
  res <- crd_cit_ext_rmd(tmp)
  expect_equal(res$citation_key, "jones2019BeaverEcology")
})

test_that("a comment across lines is read, whatever its block", {
  # pandoc hides it in some blocks and not others (a `~~~` block, raw LaTeX, a
  # list item); the audit reads its keys rather than risk a silent miss
  tmp <- write_tmp_rmd(c(
    "<!-- An earlier draft said",
    "fry counts fell in every reach [@smith2020SalmonHabitat].",
    "-->",
    "",
    "Beaver dams raise water tables in small valleys [@jones2019BeaverEcology]."
  ))
  on.exit(unlink(tmp))
  expect_equal(crd_cit_ext_rmd(tmp)$citation_key,
               c("smith2020SalmonHabitat", "jones2019BeaverEcology"))
})

test_that("an empty comment, `<!-->` or `<!--->`, hides nothing after it", {
  tmp <- write_tmp_rmd(
    "Beaver dams <!--> raise water tables [@jones2019BeaverEcology] <!---> in valleys -->."
  )
  on.exit(unlink(tmp))
  expect_equal(.cit_keys_file(tmp), "jones2019BeaverEcology")
})

test_that("a comment inside a paragraph hides its key and leaves the text as written", {
  line <- paste(
    "Beaver dams raise water tables in small valleys",
    "<!-- check [@smith2020SalmonHabitat] --> [@jones2019BeaverEcology]."
  )
  tmp <- write_tmp_rmd(line)
  on.exit(unlink(tmp))
  res <- crd_cit_ext_rmd(tmp)
  expect_equal(res$citation_key, "jones2019BeaverEcology")
  expect_equal(res$paraphrase, line)
})

test_that("a comment wrapped inside a paragraph is read, since only pandoc's block parse can hide it", {
  # pandoc hides it in a top-level paragraph and not in a list item or quote;
  # the audit does not parse blocks, so it reads the key (a row to review)
  # rather than risk dropping a rendered citation unseen
  tmp <- write_tmp_rmd(c(
    "  Beaver dams raise water tables in small valleys <!-- see",
    "  also [@smith2020SalmonHabitat] --> [@jones2019BeaverEcology].",
    "",
    "> Quoted text <!-- [@doe2021NoFile] --> that cites nothing else."
  ))
  on.exit(unlink(tmp))
  res <- crd_cit_ext_rmd(tmp)
  expect_equal(res$citation_key, c("smith2020SalmonHabitat", "jones2019BeaverEcology"))
  expect_equal(res$line_num, c(2L, 2L))
})

test_that("only a closed comment hides a key, and a close before an open hides nothing", {
  tmp <- write_tmp_rmd(c(
    "Beaver dams --> raise water tables [@jones2019BeaverEcology] in valleys.",
    "",
    "Fry counts fell in every surveyed reach <!-- and [@smith2020SalmonHabitat]."
  ))
  on.exit(unlink(tmp))
  res <- crd_cit_ext_rmd(tmp)
  expect_equal(res$citation_key, c("jones2019BeaverEcology", "smith2020SalmonHabitat"))
})

test_that("an escaped `<!--` opens no comment, and an escaped backslash before one does", {
  tmp <- write_tmp_rmd(c(
    "Write \\<!-- to start a comment [@smith2020SalmonHabitat]. And <!-- x --> [@jones2019BeaverEcology].",
    "",
    "Then \\\\<!-- [@doe2021NoFile] --> beaver dams raise water tables [@jones2019BeaverEcology]."
  ))
  on.exit(unlink(tmp))
  expect_equal(.cit_keys_file(tmp),
               c("smith2020SalmonHabitat", "jones2019BeaverEcology", "jones2019BeaverEcology"))
})

test_that("a comment cannot leave the list item it opens in", {
  tmp <- write_tmp_rmd(c(
    "- Beaver dams raise water tables [@jones2019BeaverEcology].",
    "<!-- - Fry counts fell in every reach [@smith2020SalmonHabitat].",
    "- Beaver were absent from the upper reaches [@doe2021NoFile]. -->",
    "- Sediment settles behind them [@jones2019BeaverEcology]."
  ))
  on.exit(unlink(tmp))
  expect_equal(.cit_keys_file(tmp), c("jones2019BeaverEcology", "smith2020SalmonHabitat",
                                     "doe2021NoFile", "jones2019BeaverEcology"))
})

test_that("two comments on a line hide only their own keys", {
  tmp <- write_tmp_rmd(paste(
    "Beaver dams <!-- [@smith2020SalmonHabitat] --> raise water tables",
    "[@jones2019BeaverEcology] <!-- [@doe2021NoFile] --> in small valleys."
  ))
  on.exit(unlink(tmp))
  expect_equal(crd_cit_ext_rmd(tmp)$citation_key, "jones2019BeaverEcology")
})

test_that("a comment inside a code chunk is already blanked with the chunk", {
  tmp <- write_tmp_rmd(c(
    "```{r}",
    "x <- '<!--'",
    "```",
    "Beaver dams raise water tables in small valleys [@jones2019BeaverEcology].",
    "Fry counts fell in every reach [@smith2020SalmonHabitat] -->."
  ))
  on.exit(unlink(tmp))
  res <- crd_cit_ext_rmd(tmp)
  expect_equal(res$citation_key, c("jones2019BeaverEcology", "smith2020SalmonHabitat"))
})

# pandoc as the oracle (#72; research/citation-extraction.md). Every case is
# one of three: the audit reads exactly the keys pandoc reads; it reads more
# (`loud`: a row for a citation pandoc hides, which costs a review); or it
# reads fewer (`silent`: a rendered citation the audit misses). The comment
# cases probe each construct review found able to hold an `<!--` or a `-->`
# (code-check rounds 1 to 5). A change on either side moves a case between
# lists and shows here.
cite_oracle <- function(txt) {
  tf <- tempfile(fileext = ".md")
  on.exit(unlink(tf))
  writeLines(txt, tf)
  js <- system2("pandoc", c(
    "--from", "markdown+autolink_bare_uris+tex_math_single_backslash",
    "--to", "json", "--quiet", shQuote(tf)
  ), stdout = TRUE)
  keys <- character()
  walk <- function(x) {
    if (!is.list(x)) return(invisible())
    if (identical(x$t, "Cite")) {
      for (ct in x$c[[1L]]) keys <<- c(keys, ct$citationId)
    }
    for (e in x) walk(e)
  }
  walk(jsonlite::fromJSON(paste(js, collapse = ""), simplifyVector = FALSE))
  keys
}

# Whether multiset `x` is inside multiset `y`
keys_within <- function(x, y) {
  lv <- unique(c(x, y))
  all(table(factor(x, lv)) <= table(factor(y, lv)))
}

test_that("the audit reads the keys pandoc reads, and errs loud where it differs", {
  skip_on_cran()   # pandoc's reading of a form can move between its releases
  skip_if(!nzchar(Sys.which("pandoc")), "pandoc not installed")
  agree <- c(
    narrative = "As @smith2020SalmonHabitat showed.",
    bracket_two = "Shown [@smith2020SalmonHabitat; @jones2019BeaverEcology].",
    suppress = "Smith says so [-@smith2020SalmonHabitat].",
    locator = "So [@smith2020SalmonHabitat, p. 4; @jones2019BeaverEcology, ch. 2].",
    prefix = "See [see @smith2020SalmonHabitat, pp. 33-35 and passim].",
    inner_dot = "Ends @smith2020Salmon.Habitat. Next one.",
    trailing_colon = "Key [@smith2020SalmonHabitat:]",
    handle = "Ping @newgraphenv on the site.",
    bookdown_ref = "Figure \\@ref(fig:temp-plot) shows it.",
    para_one = "Text <!-- [@aaaa2020Aaaa] --> more [@bbbb2020Bbbb]",
    bullet_close = "- item <!-- [@aaaa2020Aaaa] --> [@bbbb2020Bbbb]",
    bullet_leaves = "* a <!-- [@aaaa2020Aaaa]\n* b [@bbbb2020Bbbb] -->\n* c [@cccc2020Cccc]",
    ordered_leaves = "1. a <!-- [@aaaa2020Aaaa]\n2. b [@bbbb2020Bbbb] -->\n3. c [@cccc2020Cccc]",
    fancy_leaves = "a. a <!-- [@aaaa2020Aaaa]\nb. b [@bbbb2020Bbbb] -->\nc. c [@cccc2020Cccc]",
    nested_list = "- a\n  - b <!-- [@aaaa2020Aaaa]\n  - c [@bbbb2020Bbbb] -->\n- d [@cccc2020Cccc]",
    list_cont_next = "- a\n\n  more <!-- [@aaaa2020Aaaa]\n\n- next [@bbbb2020Bbbb] -->",
    list_no_blank = "- item a [@aaaa2020Aaaa]\n<!-- - item b [@bbbb2020Bbbb]\n- item c [@cccc2020Cccc] -->\n- item d [@dddd2020Dddd].",
    list_own_lines = "- item a [@aaaa2020Aaaa]\n<!--\n- item b [@bbbb2020Bbbb]\n-->\n- item d [@dddd2020Dddd].",
    quote_one = "> Quote <!-- [@aaaa2020Aaaa] --> more [@bbbb2020Bbbb]",
    quote_escapes = "> Quote <!-- [@aaaa2020Aaaa]\n\nPara [@bbbb2020Bbbb] -->\n\nAfter [@cccc2020Cccc]",
    quote_blank = "> a <!-- [@aaaa2020Aaaa]\n\n> b [@bbbb2020Bbbb] -->",
    quote_list = "> - a <!-- [@aaaa2020Aaaa]\n> - b [@bbbb2020Bbbb] -->\n\nAfter [@cccc2020Cccc]",
    atx_close = "## H <!-- [@aaaa2020Aaaa] --> x [@bbbb2020Bbbb]",
    pipe_cell = "| c <!-- [@aaaa2020Aaaa] --> | d [@bbbb2020Bbbb] |\n|---|---|\n| e | f |",
    pipe_row = "| a <!-- [@aaaa2020Aaaa] | b |\n|---|---|\n| c [@bbbb2020Bbbb] --> | d |",
    pipe_header_out = "| a <!-- [@aaaa2020Aaaa] | b |\n|---|---|\n| c | d |\n\nPara [@bbbb2020Bbbb] -->",
    simple_table = "  a     b\n----- -----\n  x <!-- [@aaaa2020Aaaa]   y\n\nPara [@bbbb2020Bbbb] -->",
    grid_out = "+---+---+\n| a <!-- [@aaaa2020Aaaa] | b |\n+---+---+\n\nPara [@bbbb2020Bbbb] -->",
    fn_close = "Text.[^1]\n\n[^1]: Note <!-- [@aaaa2020Aaaa] --> x [@bbbb2020Bbbb]",
    fn_out = "Text.[^1]\n\n[^1]: Note <!-- [@aaaa2020Aaaa]\n\nAfter [@bbbb2020Bbbb] -->.",
    fn_two = "Text.[^1][^2]\n\n[^1]: a <!-- [@aaaa2020Aaaa]\n[^2]: b [@bbbb2020Bbbb] -->",
    inline_note = "Text ^[note <!-- [@aaaa2020Aaaa] ] more [@bbbb2020Bbbb] -->",
    deflist = "Term\n\n:   Def <!-- [@aaaa2020Aaaa]\n\nPara [@bbbb2020Bbbb] -->",
    deflist_two = "Term\n\n:   Def <!-- [@aaaa2020Aaaa]\n:   Def2 [@bbbb2020Bbbb] -->",
    line_block = "| one <!-- [@aaaa2020Aaaa]\n| two [@bbbb2020Bbbb] -->",
    html_div = "<div>\n<!-- [@aaaa2020Aaaa] -->\n</div>\n\nAfter [@bbbb2020Bbbb]",
    script = "<script>\nvar s = '<!--';\n</script>\n\nPara [@aaaa2020Aaaa] -->",
    latex_env = "\\begin{tabular}{l}\na <!-- b\n\\end{tabular}\n\nPara [@aaaa2020Aaaa] -->",
    link_text = "[text <!-- [@aaaa2020Aaaa] ](http://x.org) more [@bbbb2020Bbbb] -->",
    emphasis = "*a <!-- b* [@aaaa2020Aaaa] --> c [@bbbb2020Bbbb]",
    in_bracket = "[see <!-- [@aaaa2020Aaaa]; @bbbb2020Bbbb] -->",
    text_ref = "(ref:cap) Caption <!-- [@aaaa2020Aaaa] --> [@bbbb2020Bbbb]",
    escaped_one = "Write \\<!-- here [@aaaa2020Aaaa] . And <!-- x --> [@bbbb2020Bbbb]",
    escaped_two = "Then \\\\<!-- [@aaaa2020Aaaa] --> and [@bbbb2020Bbbb]",
    escaped_three = "Then \\\\\\<!-- [@aaaa2020Aaaa] --> and [@bbbb2020Bbbb]",
    nested = "a <!-- x <!-- [@aaaa2020Aaaa] --> [@bbbb2020Bbbb] --> [@cccc2020Cccc]",
    non_ascii = "R\u00e9sum\u00e9 \u00e9 <!-- [@aaaa2020Aaaa] --> [@bbbb2020Bbbb] \u00fc",
    unclosed = "Text <!-- open [@aaaa2020Aaaa] more.",
    close_first = "Text --> [@aaaa2020Aaaa] <!-- [@bbbb2020Bbbb] --> [@cccc2020Cccc]",
    two_inline = "A <!-- [@aaaa2020Aaaa] --> b [@bbbb2020Bbbb] <!-- [@cccc2020Cccc] --> c.",
    tilde_comment = "~~~\nx <!-- y\n~~~\n\nShown [@aaaa2020Aaaa]\n\nz -->",
    indent_comment = "Para.\n\n    code <!-- y\n\nShown [@aaaa2020Aaaa]\n\nz -->",
    autolink = "See <http://x.org/<!--> then [@aaaa2020Aaaa] and -->.",
    early_close = "Empty <!--> then [@aaaa2020Aaaa] and -->.",
    bang_close = "Text <!-- x --!> then [@aaaa2020Aaaa] -->.",
    space_close = "Text <!-- x -- > then [@aaaa2020Aaaa] -->.",
    tab_close = "Text <!-- x --\t> then [@aaaa2020Aaaa] -->.",
    formfeed_close = "Text <!-- x --\f> then [@aaaa2020Aaaa] -->.",
    dash_bang_ok = "Text <!-- x -- !> then [@aaaa2020Aaaa] -->.",
    empty_dash = "Empty <!---> then [@aaaa2020Aaaa] and -->.",
    block_early = "<!-->\ntext [@aaaa2020Aaaa]\n-->",
    block_tilde = "~~~\n\n<!-- x\n~~~\n\nShown [@aaaa2020Aaaa]\n\n<!-- y -->",
    block_script = "<script>\n\n<!-- x\n</script>\n\nShown [@aaaa2020Aaaa]\n\n<!-- y -->",
    block_latex = "\\begin{verbatim}\n\n<!-- x\n\\end{verbatim}\n\nShown [@aaaa2020Aaaa]\n\n<!-- y -->"
  )
  loud <- c(
    email = "Write to someone.else@example.org about it.",
    url = "At https://example.org/@smith2020SalmonHabitat here.",
    escaped_at = "Escaped \\@smith2020SalmonHabitat here.",
    inline_code = "Code `@smith2020SalmonHabitat` here.",
    para_lines = "Text <!-- x\n[@aaaa2020Aaaa] --> [@bbbb2020Bbbb]",
    para_blank = "Text <!-- x\n\n[@aaaa2020Aaaa]\n\n--> [@bbbb2020Bbbb]",
    block_comment = "<!-- [@aaaa2020Aaaa]\n\n-->\n\nAfter [@bbbb2020Bbbb]",
    block_indented = "  <!-- [@aaaa2020Aaaa]\n\n-->\n\nAfter [@bbbb2020Bbbb]",
    block_after_para = "Para [@aaaa2020Aaaa] .\n<!--\n\nHidden [@bbbb2020Bbbb]\n\n-->\n\nAfter [@cccc2020Cccc]",
    bullet_lazy = "- item <!-- x\nlazy [@aaaa2020Aaaa] --> [@bbbb2020Bbbb]",
    list_cont = "- a <!-- [@aaaa2020Aaaa]\n\n  more [@bbbb2020Bbbb] -->\n\nAfter [@cccc2020Cccc]",
    list_blank = "- item a [@aaaa2020Aaaa]\n\n<!--\n- item b [@bbbb2020Bbbb]\n-->\n\n- item d [@dddd2020Dddd].",
    list_then_quote = "- a <!-- [@aaaa2020Aaaa]\n> q [@bbbb2020Bbbb] -->",
    quote_lazy = "> Quote <!-- [@aaaa2020Aaaa]\nlazy [@bbbb2020Bbbb] --> after [@cccc2020Cccc]",
    quote_nested = "> > a <!-- [@aaaa2020Aaaa]\n> > b [@bbbb2020Bbbb] -->",
    quote_bare = "> a <!-- [@aaaa2020Aaaa]\n>\n> b [@bbbb2020Bbbb] -->",
    quote_heading = "> # H <!-- [@aaaa2020Aaaa]\n> text [@bbbb2020Bbbb] -->",
    atx_runs = "# H <!-- [@aaaa2020Aaaa]\n\nPara [@bbbb2020Bbbb] -->\n\nAfter [@cccc2020Cccc]",
    hashtag = "#hashtag <!-- [@aaaa2020Aaaa]\nmore [@bbbb2020Bbbb] -->",
    setext = "Head <!-- [@aaaa2020Aaaa]\n----\n\nPara [@bbbb2020Bbbb] -->",
    pipe_body_out = "| a | b |\n|---|---|\n| c <!-- [@aaaa2020Aaaa] | d |\n\nPara [@bbbb2020Bbbb] -->",
    grid_cell = "+---+---+\n| a <!-- | b |\n| [@aaaa2020Aaaa] --> | c |\n+---+---+",
    fn_cont = "Text.[^1]\n\n[^1]: Note <!-- [@aaaa2020Aaaa]\n\n    More [@bbbb2020Bbbb] -->",
    deflist_close = "Term\n\n:   Def <!-- [@aaaa2020Aaaa]\n    more [@bbbb2020Bbbb] -->",
    div_escapes = "::: note\nText <!-- [@aaaa2020Aaaa]\n:::\n\nPara [@bbbb2020Bbbb] -->",
    div_inside = "::: note\nText <!-- [@aaaa2020Aaaa]\n\nMore [@bbbb2020Bbbb] -->\n:::",
    div_fence = "::: note <!-- [@aaaa2020Aaaa]\nText [@bbbb2020Bbbb] -->\n:::",
    html_div_out = "<div>\ntext <!-- [@aaaa2020Aaaa]\n</div>\n\nPara [@bbbb2020Bbbb] -->",
    hr_inside = "Text <!-- [@aaaa2020Aaaa]\n\n***\n\nPara [@bbbb2020Bbbb] -->",
    block_multiline = "-------------\n  a       b\n------- -----\n\n<!-- x\n\n-------------\n\nShown [@aaaa2020Aaaa]\n\ny -->",
    block_list_between = "- a [@aaaa2020Aaaa]\n\n<!--\n- b [@bbbb2020Bbbb]\n-->\n\n- c [@cccc2020Cccc]",
    block_after_heading = "# Head\n\n<!--\nHidden [@aaaa2020Aaaa]\n-->\n\nAfter [@bbbb2020Bbbb]"
  )
  silent <- c(
    braces = "Braced @{smith2020SalmonHabitat} here.",
    short_key = "As shown [@doe2021].",
    link_dest = "[text](http://x.org/<!--) more [@aaaa2020Aaaa] -->",
    attr_value = "[text]{title=\"<!--\"} more [@aaaa2020Aaaa] -->",
    code_comment = "`<!--` then [@aaaa2020Aaaa] and `-->`.",
    math_comment = "Math $a <!-- b$ then [@aaaa2020Aaaa] and -->.",
    link_title = "See [t](http://x.org \"<!--\") then [@aaaa2020Aaaa] and -->.",
    autolink_angle = "See <http://x.org/a<!--b> then [@aaaa2020Aaaa] and -->.",
    script_block = "<script>var a = '<!--';</script> then [@aaaa2020Aaaa] and -->.",
    script_inline = "Text <script>var a = '<!--';</script> then [@aaaa2020Aaaa] and -->.",
    latex_verb = "See \\verb|<!--| then [@aaaa2020Aaaa] and -->.",
    superscript = "See ^<!--^ then [@aaaa2020Aaaa] and -->.",
    footnote_label = "Text[^<!--] then [@aaaa2020Aaaa] and -->.\n\n[^<!--]: The note.",
    processing = "See <?x <!-- ?> then [@aaaa2020Aaaa] and -->."
  )

  ours <- function(txt) {
    tmp <- write_tmp_rmd(strsplit(txt, "\n", fixed = TRUE)[[1L]])
    on.exit(unlink(tmp))
    .cit_keys_file(tmp)
  }
  for (n in names(agree)) {
    expect_identical(ours(agree[[n]]), cite_oracle(agree[[n]]), label = n)
  }
  for (n in names(loud)) {
    o <- ours(loud[[n]])
    p <- cite_oracle(loud[[n]])
    expect_true(length(o) > length(p) && keys_within(p, o), label = paste("loud:", n))
  }
  for (n in names(silent)) {
    o <- ours(silent[[n]])
    p <- cite_oracle(silent[[n]])
    expect_true(length(o) < length(p) && keys_within(o, p), label = paste("silent:", n))
  }
})

# Quarto cross-references (#73): `@sec-x`, `@fig-x` are Quarto's, not citations.

write_tmp_doc <- function(lines, ext) {
  tmp <- tempfile(fileext = ext)
  writeLines(lines, tmp)
  tmp
}

test_that("a Quarto cross-reference in a .qmd gives no row, and the citation beside it keeps its own", {
  doc <- c(
    "Section @sec-habitat describes the reaches surveyed for juvenile fish.",
    "",
    "As @fig-temp shows, beaver dams raise summer water tables [@jones2019BeaverEcology].",
    "",
    "The proof in @prf-bound and the note in @nte-caveat hold for every surveyed reach."
  )
  tmp <- write_tmp_doc(doc, ".qmd")
  on.exit(unlink(tmp))
  res <- crd_cit_ext_rmd(tmp)
  expect_equal(res$citation_key, "jones2019BeaverEcology")
  expect_equal(.cit_keys_file(tmp), "jones2019BeaverEcology")
})

test_that("the same text in an .Rmd keeps every key it held before", {
  tmp <- write_tmp_doc(
    "As @fig-temp shows, beaver dams raise summer water tables [@jones2019BeaverEcology].",
    ".Rmd"
  )
  on.exit(unlink(tmp))
  expect_equal(crd_cit_ext_rmd(tmp)$citation_key, c("fig-temp", "jones2019BeaverEcology"))
})

test_that("in a .qmd a key that merely starts like a prefix is still a citation", {
  tmp <- write_tmp_doc(c(
    "Beaver dams raise summer water tables [@figueroa2020Habitat; @sec2019Survey].",
    "Fry counts fell sharply in every surveyed reach [@eqbal2021-FryCounts]."
  ), ".QMD")
  on.exit(unlink(tmp))
  expect_equal(crd_cit_ext_rmd(tmp)$citation_key,
               c("figueroa2020Habitat", "sec2019Survey", "eqbal2021-FryCounts"))
})

test_that("a capitalised Quarto cross-reference, as a sentence opens with, is skipped too", {
  tmp <- write_tmp_doc(
    "As @Fig-temp shows and @Sec-habitat says, fry move upstream [@doe2021NoFile].",
    ".qmd"
  )
  on.exit(unlink(tmp))
  expect_equal(.cit_keys_file(tmp), "doe2021NoFile")
})

test_that("every Quarto cross-reference type is skipped in a .qmd", {
  refs <- paste0("@", .quarto_ref_types, "-label")
  tmp <- write_tmp_doc(paste("See", paste(refs, collapse = ", "), "for details."), ".qmd")
  on.exit(unlink(tmp))
  expect_length(.cit_keys_file(tmp), 0L)
  expect_length(.quarto_ref_types, 21L)
})
