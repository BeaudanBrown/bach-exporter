test_that("policy updates remask cached sources without rereading them", {
  root <- be_test_export_share()
  on.exit(unlink(root, recursive = TRUE))
  spec <- be_default_export_spec(root)
  spec$domains <- "participants"
  spec$output$path <- file.path(root, "result.csv")
  be_test_read_export(spec)
  store <- be_targets_store_path(file.path(
    be_local_targets_dir("synthetic-test", root),
    "export-pipeline"
  ))
  before <- targets::tar_meta(fields = c(name, time), store = store)
  dir.create(file.path(root, "config"), showWarnings = FALSE)
  jsonlite::write_json(
    list(
      rules = list(list(
        id = "remove-age",
        participant_id = "001",
        source = "redcap",
        columns = list("age"),
        reason = "synthetic test"
      ))
    ),
    file.path(root, "config", "exclusions.json"),
    auto_unbox = TRUE
  )
  masked <- be_test_read_export(spec)
  after <- targets::tar_meta(fields = c(name, time), store = store)
  expect_true(is.na(masked$data$age[[1]]))
  expect_equal(masked$manifest$exclusions_applied$masked_values, 1L)
  for (target in c("export_source_redcap", "export_source_labels")) {
    expect_length(before$time[before$name == target], 1L)
    expect_equal(
      before$time[before$name == target],
      after$time[after$name == target]
    )
  }
})
