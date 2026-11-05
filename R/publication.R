# Publish complete files/directories on the destination filesystem. Renaming a
# directory keeps its contents together; a multi-file publication uses rollback,
# not a claim of cross-file atomicity. Never delete the only previous copy.
be_publish_files <- function(
  staged,
  destinations,
  validate = function() TRUE,
  preflight = function() TRUE,
  rename = file.rename
) {
  stopifnot(
    length(staged) > 0L,
    length(staged) == length(destinations),
    all(file.exists(staged))
  )
  parent <- dirname(destinations[[1]])
  dir.create(parent, recursive = TRUE, showWarnings = FALSE)
  backup_dir <- be_publication_backup_path(destinations[[1]])
  lock <- filelock::lock(paste0(backup_dir, ".lock"), timeout = 0)
  if (is.null(lock)) {
    stop(
      "Another publication is in progress. Retry after it finishes.",
      call. = FALSE
    )
  }
  on.exit(filelock::unlock(lock), add = TRUE)
  if (dir.exists(backup_dir)) {
    stop(
      "An interrupted publication needs recovery; previous copies are preserved in: ",
      backup_dir,
      call. = FALSE
    )
  }
  if (identical(preflight(), FALSE)) {
    stop("Publication preflight failed.", call. = FALSE)
  }
  dir.create(backup_dir)
  backups <- file.path(backup_dir, as.character(seq_along(destinations)))
  jsonlite::write_json(
    list(destinations = destinations, backups = backups),
    file.path(backup_dir, "recovery.json"),
    auto_unbox = TRUE,
    pretty = TRUE
  )
  installed <- backed_up <- rep(FALSE, length(destinations))
  committed <- FALSE
  on.exit(
    {
      recovered <- TRUE
      if (!committed) {
        for (index in rev(seq_along(destinations))) {
          if (installed[[index]]) {
            unlink(destinations[[index]], recursive = TRUE)
          }
          if (backed_up[[index]]) {
            recovered <- isTRUE(file.rename(
              backups[[index]],
              destinations[[index]]
            )) &&
              recovered
          }
        }
      }
      if (committed || recovered) {
        unlink(backup_dir, recursive = TRUE)
      } else {
        warning(
          "Previous publication retained for recovery in: ",
          backup_dir,
          call. = FALSE
        )
      }
    },
    add = TRUE,
    after = FALSE
  )
  for (index in seq_along(destinations)) {
    destination <- destinations[[index]]
    dir.create(dirname(destination), recursive = TRUE, showWarnings = FALSE)
    if (file.exists(destination)) {
      if (!isTRUE(rename(destination, backups[[index]]))) {
        stop(
          "Cannot preserve previous publication: ",
          destination,
          call. = FALSE
        )
      }
      backed_up[[index]] <- TRUE
    }
    if (!isTRUE(rename(staged[[index]], destination))) {
      stop("Cannot publish staged output: ", destination, call. = FALSE)
    }
    installed[[index]] <- TRUE
  }
  result <- validate()
  if (identical(result, FALSE)) {
    stop("Published output validation failed.", call. = FALSE)
  }
  committed <- TRUE
  invisible(result)
}

be_publish_export <- function(data, manifest, output_path) {
  dir.create(dirname(output_path), recursive = TRUE, showWarnings = FALSE)
  staging <- tempfile(".bach-export-", tmpdir = dirname(output_path))
  dir.create(staging)
  on.exit(unlink(staging, recursive = TRUE), add = TRUE)
  csv <- file.path(staging, "output.csv")
  sidecar <- file.path(staging, "manifest.json")
  be_write_csv(data, csv)
  manifest$output_md5 <- unname(tools::md5sum(csv))
  jsonlite::write_json(manifest, sidecar, auto_unbox = TRUE, pretty = TRUE)
  be_publish_files(
    c(csv, sidecar),
    c(output_path, paste0(output_path, ".manifest.json"))
  )
  invisible(manifest)
}
