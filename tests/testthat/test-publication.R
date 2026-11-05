test_that("failed multi-file publication restores every previous file", {
  root <- tempfile("publication-")
  dir.create(root)
  on.exit(unlink(root, recursive = TRUE))
  destinations <- file.path(root, c("output.csv", "output.csv.manifest.json"))
  staged <- file.path(root, c("new-csv", "new-json"))
  for (path in destinations) {
    writeLines("previous", path)
  }
  for (path in staged) {
    writeLines("next", path)
  }
  calls <- 0L
  rename <- function(from, to) {
    calls <<- calls + 1L
    if (calls == 4L) FALSE else file.rename(from, to)
  }
  expect_error(
    be_publish_files(staged, destinations, rename = rename),
    "Cannot publish"
  )
  expect_equal(lapply(destinations, readLines), list("previous", "previous"))
  expect_false(dir.exists(be_publication_backup_path(destinations[[1]])))
})

test_that("CSV and manifest are staged before replacement and linked by checksum", {
  root <- tempfile("publication-")
  dir.create(root)
  on.exit(unlink(root, recursive = TRUE))
  path <- file.path(root, "output.csv")
  be_publish_export(data.frame(value = 1), list(version = "one"), path)
  before <- tools::md5sum(c(path, paste0(path, ".manifest.json")))
  expect_error(be_publish_export(
    data.frame(value = 2),
    list(invalid = new.env(parent = emptyenv())),
    path
  ))
  expect_identical(tools::md5sum(names(before)), before)
  manifest <- jsonlite::read_json(paste0(path, ".manifest.json"))
  expect_equal(manifest$output_md5, unname(tools::md5sum(path)))
  backup <- be_publication_backup_path(path)
  dir.create(backup)
  writeLines("previous", file.path(backup, "1"))
  expect_error(
    be_publish_export(data.frame(value = 3), list(), path),
    "needs recovery"
  )
  expect_true(file.exists(file.path(backup, "1")))
})

test_that("record publication removes stale labels while preserving schema", {
  root <- tempfile("snapshot-publication-")
  dir.create(file.path(root, "snapshots", "redcap", "schema"), recursive = TRUE)
  on.exit(unlink(root, recursive = TRUE))
  schema <- file.path(root, "snapshots", "redcap", "schema", "schema.json")
  writeLines("{}", schema)
  config <- list(shared_root = root)
  records <- list(
    raw = data.frame(idno = "001", value = 1),
    labels = data.frame(idno = "001", value = "First")
  )
  first <- be_admin_write_records_snapshot(config, records)
  expect_true(file.exists(first$paths$labels))
  records$labels <- NULL
  second <- be_admin_write_records_snapshot(config, records)
  expect_false(file.exists(second$paths$labels))
  expect_true(file.exists(schema))
  expect_null(second$metadata$files$labels)
})

test_that("a failed refresh cannot publish one new family with another old family", {
  root <- be_test_export_share()
  on.exit(unlink(root, recursive = TRUE))
  before <- be_input_version(be_snapshot_file_path(root, "redcap", "raw.csv"))
  api <- stats::setNames(
    rep(list(function(rcon) data.frame(name = "synthetic")), 5L),
    c(
      "export_project_info",
      "export_events",
      "export_instruments",
      "export_field_names",
      "export_metadata"
    )
  )
  api$export_records_typed <- function(rcon, ...) {
    if (identical(rcon, "psg")) {
      stop("synthetic PSG failure")
    }
    data.frame(idno = "001", age = 99)
  }
  config <- list(
    shared_root = root,
    connection_name = "main",
    psg_connection_name = "psg"
  )
  envir <- new.env(parent = emptyenv())
  unlocker <- function(config, envir) assign("main", "main", envir = envir)
  psg_unlocker <- function(config, envir) assign("psg", "psg", envir = envir)
  expect_error(
    be_admin_execute_refresh(
      config,
      envir,
      api = api,
      unlocker = unlocker,
      psg_unlocker = psg_unlocker
    ),
    "synthetic PSG failure"
  )
  expect_identical(be_input_version(before$path), before)
})

test_that("published build IDs are immutable code identities", {
  root <- be_test_export_share()
  stage <- tempfile("publication-stage-")
  on.exit(unlink(c(root, stage), recursive = TRUE))
  be_stage_shared_app(
    stage,
    repo_root = normalizePath("../.."),
    build_id = "synthetic-test",
    include_side_data = FALSE
  )
  path <- file.path(stage, "app", "app.R")
  write("# synthetic changed code", path, append = TRUE)
  previous <- tools::md5sum(file.path(root, "app", "app.R"))
  expect_error(be_publish_shared_app(stage, root), "new build ID")
  expect_identical(tools::md5sum(names(previous)), previous)
})

test_that("launch sources are pinned and active apps reject changed builds", {
  root <- be_test_export_share()
  on.exit(unlink(root, recursive = TRUE))
  pinned <- be_pin_release_sources(file.path(root, "app"))
  on.exit(pinned$cleanup(), add = TRUE)
  original <- readLines(file.path(pinned$root, "app.R"))
  write("# changed after copy", file.path(root, "app", "app.R"), append = TRUE)
  expect_equal(readLines(file.path(pinned$root, "app.R")), original)
  withr::local_options(list(
    bachExporter.active_release = list(
      shared_root = normalizePath(root, winslash = "/"),
      build_id = "previous"
    )
  ))
  expect_error(be_assert_export_generation(root), "updated")
  dir.create(be_publication_backup_path(file.path(root, "snapshots", "redcap")))
  expect_error(be_assert_export_generation(root), "publication")
})
