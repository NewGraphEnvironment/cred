test_that("crd_sent_ext_key isolates narrative citation sentence", {
  line <- paste(
    "@smith2020 documented that beaver dams reduce temperatures.",
    "@jones2021 confirmed the effect with analogues."
  )
  expect_match(crd_sent_ext_key(line, "smith2020"), "beaver dams")
  expect_no_match(crd_sent_ext_key(line, "smith2020"), "analogues")

  expect_match(crd_sent_ext_key(line, "jones2021"), "analogues")
  expect_no_match(crd_sent_ext_key(line, "jones2021"), "beaver dams")
})

test_that("crd_sent_ext_key handles parenthetical citation at end of sentence", {
  line <- "Temperatures were 2 degrees lower in restored reaches [@smith2020]."
  result <- crd_sent_ext_key(line, "smith2020")
  expect_match(result, "Temperatures were 2 degrees lower")
})

test_that("crd_sent_ext_key does not split inside compound brackets", {
  line <- "Restoration improves habitat [@smith2020; @jones2021]. Other effects noted."
  result_s <- crd_sent_ext_key(line, "smith2020")
  result_j <- crd_sent_ext_key(line, "jones2021")
  expect_match(result_s, "Restoration improves habitat")
  expect_match(result_j, "Restoration improves habitat")
  expect_no_match(result_s, "Other effects")
})

test_that("crd_sent_ext_key does not split on et al.", {
  line <- paste(
    "The Price et al. State of Knowledge Report [@price2026] is the primary source.",
    "Other sources were also consulted."
  )
  result <- crd_sent_ext_key(line, "price2026")
  expect_match(result, "State of Knowledge Report")
  expect_match(result, "primary source")
})

test_that("crd_sent_ext_key falls back to full line for short fragment", {
  line <- "See [@smith2020]."
  result <- crd_sent_ext_key(line, "smith2020")
  expect_equal(result, "See [@smith2020].")
})

test_that("crd_sent_ext_key falls back to full line for lowercase-start fragment", {
  line <- "Rearing success was low; stream temperatures exceeded tolerance [@smith2020]."
  result <- crd_sent_ext_key(line, "smith2020")
  # fragment would start with "stream" (lowercase after ;) — should get full line
  expect_match(result, "Rearing success was low")
})

test_that("crd_sent_ext_key type checks", {
  expect_error(crd_sent_ext_key(123, "key"))
  expect_error(crd_sent_ext_key("line", 123))
})

test_that("crd_sent_ext_key isolates a sentence inside a joined paragraph", {
  para <- paste(
    "Sediment loading increased after the road was built in the upper basin.",
    "Spawning gravel quality declined in the years that followed [@smith2020SalmonHabitat].",
    "Beaver dams were common on the tributaries."
  )
  expect_equal(
    crd_sent_ext_key(para, "smith2020SalmonHabitat"),
    "Spawning gravel quality declined in the years that followed [@smith2020SalmonHabitat]"
  )
  # The split consumes the period between sentences, as it always has: stored
  # paraphrases depend on it, so a mid-paragraph sentence carries none.
})

# --- the pieces crd_sent_ext_key() is built from (#65) -----------------------

test_that(".sent_frags returns each fragment and where it starts, searching forward", {
  x <- "X Dams hold water [@k]. Dams hold water [@k]. Third sentence here."
  fr <- .sent_frags(x)
  expect_equal(fr$frag, c("X Dams hold water [@k]", "Dams hold water [@k]", "Third sentence here."))
  # A search from the start of the string finds the second fragment at 3
  expect_equal(fr$start, c(1L, 25L, 47L))
  end <- 0L
  for (i in seq_along(fr$frag)) {
    expect_equal(substring(x, fr$start[i], fr$start[i] + nchar(fr$frag[i]) - 1L), fr$frag[i])
    expect_gt(fr$start[i], end)
    end <- fr$start[i] + nchar(fr$frag[i]) - 1L
  }

  y <- "Caf\u00e9 temperatures rose in summer [@k]. Caf\u00e9 temperatures rose in summer [@k]."
  fy <- .sent_frags(y)
  expect_equal(length(fy$frag), 2L)
  expect_equal(substring(y, fy$start[2], fy$start[2] + nchar(fy$frag[2]) - 1L), fy$frag[2])
  expect_gt(fy$start[2], nchar(fy$frag[1]))
})

test_that(".sent_cites counts a key's citations by crd_sent_ext_key()'s matcher", {
  frags <- c("A [@smith2020] and @smith2020 again", "B [@smith2020-suppl]", "C [@smith2020b]")
  # The matcher accepts `-` after the key, and not a letter or digit
  expect_equal(.sent_cites(frags, "smith2020"), c(2L, 1L, 0L))
})

test_that(".sent_informative is the fallback test crd_sent_ext_key() applies", {
  expect_true(.sent_informative("Beaver dams raise water tables in small valleys [@k]", 40L))
  expect_false(.sent_informative("See [@k]", 40L))
  expect_false(.sent_informative("stream temperatures exceeded tolerance in most reaches [@k]", 40L))
  expect_false(.sent_informative("- a list item long enough to pass the length test [@k]", 40L))
})
