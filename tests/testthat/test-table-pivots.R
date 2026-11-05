test_that("repeat pivots preserve slot policy, types, column order and ownership", {
  input <- data.table::data.table(
    participant_id = c("002", "001", "001", "001"),
    event_name = "Baseline",
    year = "baseline",
    repeat_instance = c("10", "1", NA, "2"),
    name = c("B", "first", "fallback", "last"),
    dose = c(10, 1, 2, NA_real_)
  )
  original <- data.table::copy(input)
  keys <- be_event_key_columns()
  key_order <- as.data.frame(input[c(1, 2), ..keys])
  wide <- be_pivot_repeat_rows(
    input,
    keys,
    c("name", "dose"),
    "med",
    duplicate_policy = "last",
    key_order = key_order
  )
  expect_equal(input, original)
  expect_equal(
    names(wide),
    c(
      keys,
      "name_med_10",
      "dose_med_10",
      "name_med_01",
      "dose_med_01",
      "name_med_02",
      "dose_med_02"
    )
  )
  expect_equal(wide$name_med_02, c("last", NA_character_))
  expect_type(wide$dose_med_02, "double")
  expect_true(all(is.na(wide$dose_med_02)))
  expect_error(
    be_pivot_repeat_rows(
      input,
      keys,
      "name",
      "med",
      duplicate_policy = "error"
    ),
    "Duplicate repeating"
  )
})

test_that("wide named columns refuse accidental count aggregation", {
  input <- data.frame(
    participant_id = c("001", "001"),
    sample = "csf",
    value = c(1, 2)
  )
  expect_error(
    be_pivot_named_columns(input, "participant_id", "sample", "value"),
    "Duplicate wide-output"
  )
  result <- be_pivot_named_columns(
    input[1, ],
    "participant_id",
    "sample",
    "value"
  )
  expect_equal(names(result), c("participant_id", "value_csf"))
  expect_equal(result$value_csf, 1)
  expect_equal(
    be_reduce_redcap_rows(
      input[c(1, 1), "participant_id", drop = FALSE],
      "participant_id"
    )$participant_id,
    "001"
  )
})
