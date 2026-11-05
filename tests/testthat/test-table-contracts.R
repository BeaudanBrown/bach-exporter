test_that("CSV processing preserves textual identities and quoted values", {
  path <- tempfile(fileext = ".csv")
  on.exit(unlink(path))
  input <- data.frame(
    participant_id = c("0001", "0002", "0003"),
    current_postcode = c("0800", "3000", NA),
    value = c(1.25, NA, 0),
    note = c('A, "quoted" value', "two\nlines", ""),
    date = c("2026-01-01", NA, "2026-01-03")
  )
  be_write_csv(input, path)
  output <- be_read_csv(path)
  expect_equal(output, input)
})

test_that("CSV parsing preserves unquoted text whitespace like the reference reader", {
  path <- tempfile(fileext = ".csv")
  on.exit(unlink(path))
  writeLines(c("note,value", "  spaced  ,1", "plain,2"), path)
  expect_equal(be_read_csv(path), utils::read.csv(path, check.names = FALSE))
})

test_that("masking returns explicit audit and never mutates shared data.tables", {
  input <- data.table::data.table(idno = c("001", "002"), score = c(10, 20))
  original <- data.table::copy(input)
  rules <- list(
    list(
      id = "first",
      participant_id = "1",
      source = "redcap",
      columns = "score"
    ),
    list(
      id = "second",
      participant_id = "1",
      source = "redcap",
      columns = "score"
    )
  )
  result <- be_mask_source(input, "redcap", rules)
  expect_equal(input, original)
  expect_true(data.table::is.data.table(result$data))
  expect_equal(result$data$score, c(NA_real_, 20))
  expect_equal(
    vapply(result$audit, `[[`, integer(1), "masked_values"),
    c(1L, 0L)
  )
})

test_that("compound keys distinguish missing keys and literal sentinel values", {
  input <- data.frame(
    participant_id = c("001", "001"),
    event_name = c(NA, "<NA>"),
    year = "baseline",
    value = c(1, 2)
  )
  reduced <- be_reduce_redcap_rows(input, be_event_key_columns())
  expect_equal(nrow(reduced), 2L)
  output <- input[2:1, be_event_key_columns()]
  attached <- be_attach_keyed_columns(
    output,
    input,
    be_event_key_columns(),
    "synthetic"
  )
  expect_equal(attached$value, c(2, 1))
})

test_that("empty year selections and narrower cohorts cannot retain stale reductions", {
  raw <- be_prepare_redcap_snapshot(data.frame(
    idno = c("BACH001", "BACH002"),
    redcap_event_name = "Baseline",
    value = c(1, 2)
  ))
  prepared <- be_attach_redcap_reductions(raw)
  expect_equal(nrow(be_filter_years(prepared, character())), 0L)
  filtered <- be_filter_participants(prepared, "001")
  expect_null(be_redcap_event_rows(filtered))
  rebuilt <- be_attach_redcap_reductions(filtered)
  expect_equal(be_redcap_event_rows(rebuilt)$participant_id, "001")
})
