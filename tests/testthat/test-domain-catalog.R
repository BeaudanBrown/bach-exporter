test_that("every selectable domain has one complete executable descriptor", {
  catalog <- be_domain_catalog()
  expect_setequal(names(catalog), be_domain_ids())
  expect_setequal(names(catalog), be_supported_export_domains())
  expect_false(anyDuplicated(names(catalog)) > 0L)
  for (id in names(catalog)) {
    entry <- catalog[[id]]
    expect_true(nzchar(entry$label), info = id)
    expect_true(entry$level %in% c("event", "participant"), info = id)
    builder <- get(entry$builder, mode = "function")
    expect_true(
      all(names(entry$arguments) %in% names(formals(builder))),
      info = id
    )
    fields <- unlist(entry$arguments, use.names = FALSE)
    expect_true(
      all(
        fields %in%
          c(
            "years",
            "cat_labels",
            "shared_root",
            names(be_export_context_target_names()),
            names(be_export_intermediate_target_names())
          )
      ),
      info = id
    )
  }
  expect_equal(catalog$olfactory$row_scope, "nonrepeating_event")
})

test_that("SES needs only its own source and label changes reuse numeric domains", {
  root <- be_test_export_share()
  on.exit(unlink(root, recursive = TRUE))
  dir.create(file.path(root, "side-data"))
  utils::write.csv(
    data.frame(
      POA_CODE_2016 = c("3000", "3001"),
      MB_CODE_2016 = c("M1", "M2"),
      decile_aus = c(9, 4),
      percentile_aus = c(90, 40),
      decile_state = c(8, 5),
      percentile_state = c(80, 50)
    ),
    file.path(root, "side-data", "absdf.csv"),
    row.names = FALSE
  )
  spec <- be_default_export_spec(root)
  spec$domains <- c("participants", "ses")
  spec$options$cat_labels <- "numbered"
  spec$output$path <- file.path(root, "result.csv")
  expect_true(be_validate_export_spec(spec)$ok)
  first <- be_test_read_export(spec)
  store <- be_targets_store_path(file.path(
    be_local_targets_dir("synthetic-test", root),
    "export-pipeline"
  ))
  before <- targets::tar_meta(fields = c(name, time), store = store)
  spec$options$cat_labels <- "named"
  second <- be_test_read_export(spec)
  after <- targets::tar_meta(fields = c(name, time), store = store)
  expect_equal(first$data$ses_decile_aus, second$data$ses_decile_aus)
  expect_equal(second$data$sex, c("Male", "Female"))
  expect_equal(
    before$time[before$name == "export_domain_ses"],
    after$time[after$name == "export_domain_ses"]
  )
})
