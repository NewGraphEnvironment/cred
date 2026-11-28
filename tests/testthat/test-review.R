# test-review.R — review app helpers and server (#21, #18)

review_rows <- function() {
  tibble::tibble(
    row_id       = 1:5,
    section      = "intro",
    claim_group  = c(7L, 3L, 7L, 9L, 3L),
    citation_key = c("a2020xxxxx", "b2020xxxxx", "c2020xxxxx", "d2020xxxxx", "e2020xxxxx"),
    paraphrase   = c("claim A", "claim B", "claim A", "claim C", "claim B"),
    verified     = "auto"
  )
}

test_that(".review_sort puts a group's rows together, groups in document order", {
  d <- review_rows()
  expect_equal(cred:::.review_sort(d, d)$row_id, c(1L, 3L, 2L, 5L, 4L))
})

test_that(".review_sort orders a filtered subset by groups of the full audit", {
  d <- review_rows()
  sub <- d[c(5L, 3L, 2L), ]
  expect_equal(cred:::.review_sort(sub, d)$row_id, c(3L, 2L, 5L))
})

test_that(".review_sort falls back to row order without claim_group", {
  d <- review_rows()
  d$claim_group <- NULL
  expect_equal(cred:::.review_sort(d[c(4L, 1L), ], d)$row_id, c(1L, 4L))
})

test_that(".review_group_label names a group of more than one citation", {
  d <- review_rows()
  expect_equal(cred:::.review_group_label(d[1L, ], d), "Group 7, 2 citations")
  expect_null(cred:::.review_group_label(d[4L, ], d))
  d$claim_group <- NULL
  expect_null(cred:::.review_group_label(d[1L, ], d))
})
