test_that("named exports match labelled records independently of file order", {
  root <- be_test_export_share()
  on.exit(unlink(root, recursive = TRUE))
  for (view in c("raw", "labels")) {
    path <- be_snapshot_file_path(root, "redcap", paste0(view, ".csv"))
    rows <- utils::read.csv(path)
    rows$olfactory_pen1 <- if (view == "raw") c(1, 2) else c("First", "Second")
    if (view == "labels") {
      rows <- rows[2:1, ]
    }
    utils::write.csv(rows, path, row.names = FALSE)
  }
  spec <- be_default_export_spec(root)
  spec$domains <- c("participants", "olfactory")
  spec$output$path <- file.path(root, "result.csv")
  out <- be_test_read_export(spec)$data
  expect_equal(out$sex, c("Male", "Female"))
  expect_equal(out$olfactory_pen1, c("First", "Second"))
})

test_that("label presentation uses the contributing source record and preserves numbers", {
  raw <- data.frame(
    participant_id = "001",
    event_name = "Baseline",
    year = "baseline",
    redcap_repeat_instrument = c(NA, "medications"),
    redcap_repeat_instance = c(NA, 1),
    code = c(NA, 2),
    age = c(99, NA)
  )
  labels <- raw[2:1, ]
  labels$code <- c("Second", NA)
  labels$age <- c(NA, 70)
  output <- data.frame(
    participant_id = "001",
    event_name = "Baseline",
    year = "baseline",
    code = 2,
    age = 99
  )
  result <- be_apply_event_labels(output, raw, labels)
  expect_equal(result$code, "Second")
  expect_equal(result$age, 99)
  labels <- labels[2, ]
  expect_equal(be_apply_event_labels(output, raw, labels)$code, 2)
})
