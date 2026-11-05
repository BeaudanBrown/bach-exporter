test_that("targets materializes reduced row sets instead of hiding copies on raw tables", {
  root <- be_test_export_share()
  on.exit(unlink(root, recursive = TRUE))
  spec <- be_default_export_spec(root)
  spec$domains <- c("participants", "moca", "olfactory", "cesd")
  spec$output$path <- file.path(root, "result.csv")
  result <- be_test_read_export(spec)
  expect_equal(nrow(result$data), 2L)
  store <- be_targets_store_path(file.path(
    be_local_targets_dir("synthetic-test", root),
    "export-pipeline"
  ))
  raw <- targets::tar_read_raw("export_domain_redcap", store = store)
  event <- targets::tar_read_raw("export_event_rows", store = store)
  baseline <- targets::tar_read_raw(
    "export_baseline_redcap_rows",
    store = store
  )
  annual <- targets::tar_read_raw("export_participant_year_rows", store = store)
  for (table in list(raw, event, baseline, annual)) {
    expect_null(attr(table, "bach_redcap_event_rows"))
    expect_null(attr(table, "bach_redcap_baseline_rows"))
    expect_null(attr(table, "bach_redcap_participant_year_rows"))
  }
  expect_equal(attr(event, "bach_reduced_keys"), be_event_key_columns())
  expect_equal(attr(baseline, "bach_reduced_keys"), "participant_id")
  expect_equal(attr(annual, "bach_reduced_keys"), c("participant_id", "year"))
})
