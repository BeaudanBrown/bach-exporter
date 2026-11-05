# Content identities, not modification times, define reusable external inputs.
# Missing optional files have an identity too, so creation/removal invalidates
# their consumers. Hashes contain no participant values or exclusions rules.
be_input_version <- function(path) {
  if (is.null(path) || !nzchar(path)) {
    return(list(path = NULL, md5 = NULL))
  }
  path <- normalizePath(path, winslash = "/", mustWork = FALSE)
  if (!file.exists(path)) {
    return(list(path = path, md5 = NULL))
  }
  hash <- unname(tools::md5sum(path))
  if (is.na(hash)) {
    stop("Cannot fingerprint export input: ", path, call. = FALSE)
  }
  list(path = path, md5 = hash)
}

be_assert_input_versions <- function(versions) {
  for (version in versions) {
    if (!identical(be_input_version(version$path), version)) {
      stop(
        "An export input changed during the run. Retry after the refresh completes: ",
        version$path,
        call. = FALSE
      )
    }
  }
  invisible(TRUE)
}

be_export_input_paths <- function(shared_root, subset_file = NULL) {
  c(
    be_snapshot_paths(shared_root),
    list(
      exclusions = file.path(shared_root, "config", "exclusions.json"),
      app_manifest = be_shared_manifest_path(shared_root),
      subset = subset_file,
      ses = be_side_data_file_path(shared_root, "absdf.csv"),
      aria = be_side_data_file_path(shared_root, "RA_2016_AUST.csv"),
      mri = be_side_data_file_path(shared_root, "global_n241.csv"),
      psg_powerspec = be_side_data_file_path(shared_root, "psg_powerspec.csv")
    )
  )
}

be_export_required_inputs <- function(spec) {
  domains <- spec$domains %||% character()
  inputs <- c(
    "redcap_raw",
    "redcap_metadata",
    "psg_metadata",
    "biomarkers_metadata",
    "snapshot_index",
    "app_manifest",
    "exclusions",
    "subset"
  )
  if (identical(spec$options$cat_labels %||% "named", "named")) {
    inputs <- c(inputs, "redcap_labels")
  }
  if (any(c("ses", "aria") %in% domains)) {
    inputs <- c(inputs, "ses")
  }
  if ("aria" %in% domains) {
    inputs <- c(inputs, "aria")
  }
  if ("mri" %in% domains) {
    inputs <- c(inputs, "mri")
  }
  if ("biomarkers" %in% domains) {
    inputs <- c(inputs, "biomarkers_raw")
  }
  if (any(c("psg_summary", "psg_full") %in% domains)) {
    inputs <- c(inputs, "psg_raw")
  }
  if ("psg_powerspec" %in% domains) {
    inputs <- c(inputs, "psg_powerspec")
  }
  unique(inputs)
}

be_export_input_targets <- function(spec, shared_root) {
  paths <- be_export_input_paths(shared_root, spec$cohort$subset_file %||% NULL)
  input_targets <- lapply(names(paths), function(name) {
    targets::tar_target_raw(
      paste0("input_", name),
      substitute(be_input_version(path), list(path = paths[[name]])),
      cue = targets::tar_cue(mode = "always")
    )
  })
  selected <- be_export_required_inputs(spec)
  versions <- as.call(c(
    quote(list),
    stats::setNames(lapply(paste0("input_", selected), as.name), selected)
  ))
  c(
    input_targets,
    list(targets::tar_target_raw("export_input_versions", versions))
  )
}
