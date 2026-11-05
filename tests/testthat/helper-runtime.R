# Tests must not inherit administrator credentials/configuration or write to a
# researcher's real cache, history, or configuration directories.
test_environment <- testthat::teardown_env()
admin_variables <- grep("^BACH_", names(Sys.getenv()), value = TRUE)
withr::local_envvar(
  stats::setNames(rep(NA_character_, length(admin_variables)), admin_variables),
  .local_envir = test_environment
)
test_state <- tempfile("bach-test-state-")
withr::defer(unlink(test_state, recursive = TRUE), envir = test_environment)
withr::local_options(
  list(
    bachExporter.local_config_dir = file.path(test_state, "config"),
    bachExporter.local_cache_dir = file.path(test_state, "cache"),
    bachExporter.local_data_dir = file.path(test_state, "data"),
    bachExporter.parallel_workers = 1L
  ),
  .local_envir = test_environment
)
# Existing source-level tests use the same definitions as the development graph.
# Installed-package/worker behavior is verified separately in fresh processes.
for (path in sort(list.files(
  "../../R",
  pattern = "[.]R$",
  full.names = TRUE
))) {
  sys.source(path, envir = .GlobalEnv)
}

be_test_export_share <- function() {
  root <- tempfile("synthetic-share-")
  be_stage_shared_app(
    output_root = root,
    repo_root = normalizePath("../.."),
    build_id = "synthetic-test",
    include_side_data = FALSE
  )
  dir.create(file.path(root, "snapshots", "redcap"), recursive = TRUE)
  raw <- data.frame(
    idno = c("BACH001", "BACH002"),
    redcap_event_name = "Baseline",
    redcap_repeat_instrument = NA_character_,
    redcap_repeat_instance = NA_integer_,
    age = c(70, 71),
    sex = c(1, 2),
    pp_date = c("2026-01-01", "2026-01-02"),
    current_postcode = c("3000", "3001")
  )
  utils::write.csv(
    raw,
    be_snapshot_file_path(root, "redcap", "raw.csv"),
    row.names = FALSE
  )
  raw$sex <- c("Male", "Female")
  utils::write.csv(
    raw,
    be_snapshot_file_path(root, "redcap", "labels.csv"),
    row.names = FALSE
  )
  jsonlite::write_json(
    list(source = "synthetic", refreshed_at = "first"),
    be_snapshot_file_path(root, "redcap", "metadata.json"),
    auto_unbox = TRUE
  )
  jsonlite::write_json(
    list(families = "redcap"),
    be_snapshot_file_path(root, "sidecars", "snapshot-index.json"),
    auto_unbox = TRUE
  )
  root
}

be_test_read_export <- function(spec) {
  result <- run_export(spec, parallel_workers = 1L)
  list(
    data = utils::read.csv(
      result$output,
      colClasses = c(participant_id = "character"),
      check.names = FALSE
    ),
    manifest = jsonlite::read_json(result$manifest, simplifyVector = TRUE)
  )
}
