test_that("warm exports observe snapshot, label, and metadata replacements", {
  root <- be_test_export_share()
  on.exit(unlink(root, recursive = TRUE))
  spec <- be_default_export_spec(root)
  spec$output$path <- file.path(root, "result.csv")
  first <- be_test_read_export(spec)
  expect_equal(first$data$age, c(70, 71))

  raw_path <- be_snapshot_file_path(root, "redcap", "raw.csv")
  raw <- utils::read.csv(raw_path)
  raw$age[1] <- 99
  utils::write.csv(raw, raw_path, row.names = FALSE)
  label_path <- be_snapshot_file_path(root, "redcap", "labels.csv")
  labels <- utils::read.csv(label_path)
  labels$age[1] <- 99
  labels$sex[1] <- "Updated label"
  utils::write.csv(labels, label_path, row.names = FALSE)
  jsonlite::write_json(
    list(source = "synthetic", refreshed_at = "second"),
    be_snapshot_file_path(root, "redcap", "metadata.json"),
    auto_unbox = TRUE
  )

  second <- be_test_read_export(spec)
  expect_equal(second$data$age, c(99, 71))
  expect_equal(second$data$sex, c("Updated label", "Female"))
  expect_equal(second$manifest$snapshot_metadata$redcap$refreshed_at, "second")
})
