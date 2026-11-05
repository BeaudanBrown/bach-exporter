test_that("subset and lookup contents invalidate independently of paths", {
  root <- be_test_export_share()
  on.exit(unlink(root, recursive = TRUE))
  dir.create(file.path(root, "side-data"))
  ses_path <- file.path(root, "side-data", "absdf.csv")
  ses <- data.frame(
    POA_CODE_2016 = c("3000", "3001"),
    MB_CODE_2016 = c("MB1", "MB2"),
    decile_aus = c(9, 4),
    percentile_aus = c(90, 40),
    decile_state = c(8, 5),
    percentile_state = c(80, 50)
  )
  utils::write.csv(ses, ses_path, row.names = FALSE)
  # The legacy validator requires both lookup files when SES is selected.
  utils::write.csv(
    data.frame(MB_CODE_2016 = c("MB1", "MB2")),
    file.path(root, "side-data", "RA_2016_AUST.csv"),
    row.names = FALSE
  )
  subset <- file.path(root, "subset.txt")
  writeLines("BACH001", subset)
  spec <- be_default_export_spec(root)
  spec$domains <- c("participants", "ses")
  spec$options$cat_labels <- "numbered"
  spec$cohort$subset_file <- subset
  spec$output$path <- file.path(root, "result.csv")
  first <- be_test_read_export(spec)
  expect_equal(first$data$participant_id, "001")
  expect_equal(first$data$ses_decile_aus, 9)
  ses$decile_aus[1] <- 1
  utils::write.csv(ses, ses_path, row.names = FALSE)
  second <- be_test_read_export(spec)
  expect_equal(second$data$ses_decile_aus, 1)
  writeLines("BACH002", subset)
  third <- be_test_read_export(spec)
  expect_equal(third$data$participant_id, "002")
  expect_equal(third$data$ses_decile_aus, 4)

  store <- be_targets_store_path(file.path(
    be_local_targets_dir("synthetic-test", root),
    "export-pipeline"
  ))
  before <- targets::tar_meta(fields = c(name, time), store = store)
  spec$output$path <- file.path(root, "another.csv")
  fourth <- be_test_read_export(spec)
  after <- targets::tar_meta(fields = c(name, time), store = store)
  expect_equal(fourth$data, third$data)
  expect_equal(
    before$time[before$name == "export_domain_participants"],
    after$time[after$name == "export_domain_participants"]
  )
})

test_that("optional labelled snapshots can appear and disappear in a warm cache", {
  root <- be_test_export_share()
  on.exit(unlink(root, recursive = TRUE))
  path <- be_snapshot_file_path(root, "redcap", "labels.csv")
  labels <- readLines(path)
  unlink(path)
  spec <- be_default_export_spec(root)
  spec$output$path <- file.path(root, "result.csv")
  expect_equal(be_test_read_export(spec)$data$sex, c(1, 2))
  writeLines(labels, path)
  expect_equal(be_test_read_export(spec)$data$sex, c("Male", "Female"))
  unlink(path)
  expect_equal(be_test_read_export(spec)$data$sex, c(1, 2))
})
