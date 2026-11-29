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

test_that("a key cited in two sentences of one paragraph gets both, at its first line", {
  tmp <- write_tmp_rmd(c(
    "Beaver dams raise water tables in small valleys [@jones2019BeaverEcology].",
    "Sediment settles behind them over several",
    "seasons [@jones2019BeaverEcology]."
  ))
  on.exit(unlink(tmp))
  res <- crd_cit_ext_rmd(tmp)
  expect_equal(nrow(res), 1L)
  expect_equal(res$line_num, 1L)
  expect_match(res$paraphrase, "^Beaver dams raise .* Sediment settles behind them over several seasons")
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
