# Content identities, not modification times, define reusable external inputs.
# Missing optional files have an identity too, so creation/removal invalidates
# their consumers. Hashes contain no participant values or exclusions rules.
be_assert_export_generation <- function(shared_root) {
  destinations <- file.path(
    shared_root,
    c("app", "snapshots/redcap", "snapshots/redcap/schema")
  )
  pending <- vapply(
    destinations,
    function(path) dir.exists(be_publication_backup_path(path)),
    logical(1)
  )
  if (any(pending)) {
    stop(
      "Shared data or app publication is in progress or needs administrator recovery. Retry after publication completes.",
      call. = FALSE
    )
  }
  active <- getOption("bachExporter.active_release", NULL)
  if (
    !is.null(active) &&
      identical(
        normalizePath(shared_root, winslash = "/", mustWork = FALSE),
        active$shared_root
      ) &&
      !identical(be_read_build_id(shared_root), active$build_id)
  ) {
    stop(
      "The shared app has been updated. Close and relaunch the exporter before exporting.",
      call. = FALSE
    )
  }
  invisible(TRUE)
}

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
  catalog <- be_domain_catalog()
  unique(c(
    inputs,
    unlist(
      lapply(domains, function(id) catalog[[id]]$sources),
      use.names = FALSE
    )
  ))
}

be_export_input_targets <- function(spec, shared_root) {
  paths <- be_export_input_paths(shared_root, spec$cohort$subset_file %||% NULL)
  input_targets <- lapply(names(paths), function(name) {
    targets::tar_target_raw(
      paste0("input_", name),
      substitute(be_input_version(path), list(path = paths[[name]])),
      cue = targets::tar_cue(mode = "always"),
      deployment = "main"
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
