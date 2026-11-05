be_load_admin_dotenv <- function(path = ".env") {
  if (is.null(path) || !nzchar(path) || !file.exists(path)) {
    return(FALSE)
  }

  readRenviron(normalizePath(path, winslash = "/", mustWork = TRUE))
}

be_admin_refresh_config_path <- function() {
  file.path(be_local_config_dir(), "admin-refresh.json")
}

be_admin_refresh_config <- function(config_path = NULL) {
  config_path <- config_path %||%
    Sys.getenv(
      "BACH_EXPORTER_ADMIN_CONFIG",
      unset = be_admin_refresh_config_path()
    )

  file_config <- if (file.exists(config_path)) {
    jsonlite::read_json(config_path, simplifyVector = TRUE)
  } else {
    list()
  }

  env_or_file <- function(env_name, file_name = NULL, default = NULL) {
    env_name_value <- Sys.getenv(env_name, unset = "")
    if (nzchar(env_name_value)) {
      return(env_name_value)
    }

    file_name <- file_name %||% tolower(env_name)
    file_value <- file_config[[file_name]] %||% default
    if (is.null(file_value) || !length(file_value)) {
      return(default)
    }

    file_value
  }

  env_or_file_flag <- function(env_name, file_name, default = FALSE) {
    env_name_value <- Sys.getenv(env_name, unset = "")
    if (nzchar(env_name_value)) {
      normalized <- tolower(trimws(env_name_value))
      return(normalized %in% c("1", "true", "t", "yes", "y"))
    }

    isTRUE(file_config[[file_name]] %||% default)
  }

  env_or_file_vector <- function(env_name, file_name, default = character()) {
    env_name_value <- Sys.getenv(env_name, unset = "")
    if (nzchar(env_name_value)) {
      values <- trimws(strsplit(env_name_value, ",", fixed = TRUE)[[1]])
      values <- values[nzchar(values)]
      if (length(values)) {
        return(values)
      }
    }

    value <- file_config[[file_name]] %||% default
    value <- as.character(value)
    value[nzchar(value)]
  }

  list(
    config_path = config_path,
    shared_root = file_config[["shared_root"]] %||% NULL,
    exclusions_source = file_config[["exclusions_source"]] %||% NULL,
    redcap_url = env_or_file(
      "BACH_REDCAP_URL",
      "redcap_url",
      "https://redcap.example.org/api/"
    ),
    keyring = env_or_file(
      "BACH_REDCAP_KEYRING",
      "keyring",
      "bach-exporter-admin"
    ),
    project_alias = env_or_file(
      "BACH_REDCAP_PROJECT_ALIAS",
      "project_alias",
      "bach-exporter"
    ),
    connection_name = env_or_file(
      "BACH_REDCAP_CONNECTION_NAME",
      "connection_name",
      "rcon_admin"
    ),
    psg_project_alias = env_or_file(
      "BACH_PSG_REDCAP_PROJECT_ALIAS",
      "psg_project_alias",
      "bach-exporter-psg"
    ),
    psg_connection_name = env_or_file(
      "BACH_PSG_REDCAP_CONNECTION_NAME",
      "psg_connection_name",
      "rcon_psg_admin"
    ),
    schema_snapshot_only = env_or_file_flag(
      "BACH_SCHEMA_SNAPSHOT_ONLY",
      "schema_snapshot_only",
      FALSE
    ),
    record_probe_only = env_or_file_flag(
      "BACH_RECORD_PROBE_ONLY",
      "record_probe_only",
      FALSE
    ),
    probe_records = env_or_file_vector(
      "BACH_PROBE_RECORDS",
      "probe_records",
      "10000"
    ),
    package = "redcapAPI"
  )
}

# Persist an absolute source path so later refreshes do not depend on cwd.
be_set_admin_exclusions_source <- function(
  source_path,
  config_path = be_admin_refresh_config_path()
) {
  if (!file.exists(source_path) || dir.exists(source_path)) {
    stop("Exclusions source file does not exist.", call. = FALSE)
  }
  be_validate_exclusions_file(source_path)
  config <- if (file.exists(config_path)) {
    jsonlite::read_json(config_path, simplifyVector = TRUE)
  } else {
    list()
  }
  config$exclusions_source <- normalizePath(
    source_path,
    winslash = "/",
    mustWork = TRUE
  )
  dir.create(dirname(config_path), recursive = TRUE, showWarnings = FALSE)
  jsonlite::write_json(
    config,
    config_path,
    auto_unbox = TRUE,
    pretty = TRUE,
    null = "null"
  )
  invisible(config_path)
}

be_sync_admin_exclusions <- function(config) {
  source_path <- config$exclusions_source
  if (is.null(source_path)) {
    return(invisible(NULL))
  }
  if (
    !is.character(source_path) ||
      length(source_path) != 1L ||
      is.na(source_path) ||
      !nzchar(trimws(source_path))
  ) {
    stop(
      "Configured exclusions_source must be a nonempty file path.",
      call. = FALSE
    )
  }
  if (!file.exists(source_path) || dir.exists(source_path)) {
    stop("Configured exclusions source file does not exist.", call. = FALSE)
  }
  if (is.null(config$shared_root) || !nzchar(config$shared_root)) {
    stop("Exclusions destination shared root is missing.", call. = FALSE)
  }
  destination <- file.path(config$shared_root, "config", "exclusions.json")
  be_validate_exclusions_file(source_path)
  if (
    identical(
      normalizePath(source_path, winslash = "/", mustWork = TRUE),
      normalizePath(destination, winslash = "/", mustWork = FALSE)
    )
  ) {
    return(invisible(destination))
  }

  dir.create(dirname(destination), recursive = TRUE, showWarnings = FALSE)
  staged <- tempfile(
    ".exclusions-",
    tmpdir = dirname(destination),
    fileext = ".json"
  )
  on.exit(unlink(staged), add = TRUE)
  if (!file.copy(source_path, staged)) {
    stop("Could not stage exclusions configuration.", call. = FALSE)
  }
  # Validate the exact bytes being published, including if the source changed
  # while being copied. Rename on the destination filesystem is atomic; never
  # unlink the old rules as a fallback if replacement fails.
  be_validate_exclusions_file(staged)
  if (!file.rename(staged, destination)) {
    stop(
      "Could not atomically replace exclusions configuration; existing rules were preserved.",
      call. = FALSE
    )
  }
  invisible(destination)
}

be_admin_snapshot_schema_paths <- function(shared_root) {
  schema_dir <- file.path(shared_root, "snapshots", "redcap", "schema")

  list(
    schema_dir = schema_dir,
    metadata = file.path(schema_dir, "metadata.json"),
    project_info = file.path(schema_dir, "project-info.json"),
    events = file.path(schema_dir, "events.json"),
    instruments = file.path(schema_dir, "instruments.json"),
    field_names = file.path(schema_dir, "field-names.json"),
    codebook = file.path(schema_dir, "codebook.json")
  )
}

be_admin_snapshot_redcap_paths <- function(shared_root) {
  redcap_dir <- file.path(shared_root, "snapshots", "redcap")

  list(
    redcap_dir = redcap_dir,
    raw = file.path(redcap_dir, "raw.csv"),
    labels = file.path(redcap_dir, "labels.csv"),
    metadata = file.path(redcap_dir, "metadata.json")
  )
}

be_admin_snapshot_psg_paths <- function(shared_root) {
  psg_dir <- file.path(shared_root, "snapshots", "psg")

  list(
    psg_dir = psg_dir,
    raw = file.path(psg_dir, "raw.csv"),
    metadata = file.path(psg_dir, "metadata.json")
  )
}

be_admin_snapshot_index_path <- function(shared_root) {
  file.path(shared_root, "snapshots", "sidecars", "snapshot-index.json")
}

be_validate_admin_refresh_config <- function(config) {
  if (is.null(config$shared_root) || !nzchar(config$shared_root)) {
    return(list(
      ok = FALSE,
      message = sprintf(
        "Admin refresh shared_root is missing. Use set-admin-shared-root, populate %s, or pass --shared-root.",
        config$config_path
      )
    ))
  }

  if (is.null(config$redcap_url) || !nzchar(config$redcap_url)) {
    return(list(
      ok = FALSE,
      message = sprintf(
        "Admin refresh redcap_url is missing. Set BACH_REDCAP_URL or populate %s.",
        config$config_path
      )
    ))
  }

  if (is.null(config$keyring) || !nzchar(config$keyring)) {
    return(list(
      ok = FALSE,
      message = sprintf(
        "Admin refresh keyring is not configured. Set BACH_REDCAP_KEYRING or populate %s.",
        config$config_path
      )
    ))
  }

  if (is.null(config$project_alias) || !nzchar(config$project_alias)) {
    return(list(
      ok = FALSE,
      message = sprintf(
        "Admin refresh project_alias is not configured. Set BACH_REDCAP_PROJECT_ALIAS or populate %s.",
        config$config_path
      )
    ))
  }

  if (is.null(config$connection_name) || !nzchar(config$connection_name)) {
    return(list(
      ok = FALSE,
      message = sprintf(
        "Admin refresh connection_name is not configured. Set BACH_REDCAP_CONNECTION_NAME or populate %s.",
        config$config_path
      )
    ))
  }

  if (
    is.null(config$psg_project_alias) ||
      !nzchar(config$psg_project_alias)
  ) {
    return(list(
      ok = FALSE,
      message = sprintf(
        "Admin refresh psg_project_alias is not configured. Set BACH_PSG_REDCAP_PROJECT_ALIAS or populate %s.",
        config$config_path
      )
    ))
  }

  if (
    is.null(config$psg_connection_name) ||
      !nzchar(config$psg_connection_name)
  ) {
    return(list(
      ok = FALSE,
      message = sprintf(
        "Admin refresh psg_connection_name is not configured. Set BACH_PSG_REDCAP_CONNECTION_NAME or populate %s.",
        config$config_path
      )
    ))
  }

  list(ok = TRUE, message = "Admin refresh config is valid.")
}

be_admin_refresh_plan <- function(config) {
  list(
    shared_root = config$shared_root,
    config_path = config$config_path,
    package = config$package,
    keyring = config$keyring,
    project_alias = config$project_alias,
    connection_name = config$connection_name,
    psg_project_alias = config$psg_project_alias,
    psg_connection_name = config$psg_connection_name,
    schema_snapshot_only = isTRUE(config$schema_snapshot_only),
    record_probe_only = isTRUE(config$record_probe_only),
    probe_records = config$probe_records,
    snapshot_paths = list(
      redcap_schema = be_admin_snapshot_schema_paths(config$shared_root),
      redcap_records = be_admin_snapshot_redcap_paths(config$shared_root),
      psg_records = be_admin_snapshot_psg_paths(config$shared_root)
    )
  )
}

be_admin_unlock_named_connection <- function(
  config,
  project_alias,
  connection_name,
  envir = parent.frame()
) {
  connections <- stats::setNames(project_alias, connection_name)

  redcapAPI::unlockREDCap(
    connections = connections,
    keyring = config$keyring,
    url = config$redcap_url,
    envir = envir
  )
}

be_admin_unlock_connections <- function(config, envir = parent.frame()) {
  be_admin_unlock_named_connection(
    config = config,
    project_alias = config$project_alias,
    connection_name = config$connection_name,
    envir = envir
  )
}

be_admin_unlock_psg_connection <- function(config, envir = parent.frame()) {
  be_admin_unlock_named_connection(
    config = config,
    project_alias = config$psg_project_alias,
    connection_name = config$psg_connection_name,
    envir = envir
  )
}

be_admin_init_connections <- function(config, envir = parent.frame()) {
  be_admin_unlock_connections(config, envir = envir)
  be_admin_unlock_psg_connection(config, envir = envir)
}

be_admin_redcap_api_functions <- function() {
  list(
    export_project_info = redcapAPI::exportProjectInformation,
    export_events = redcapAPI::exportEvents,
    export_instruments = redcapAPI::exportInstruments,
    export_field_names = redcapAPI::exportFieldNames,
    export_metadata = redcapAPI::exportMetaData,
    export_records_typed = redcapAPI::exportRecordsTyped,
    raw_cast = redcapAPI::raw_cast,
    default_cast_character = redcapAPI::default_cast_character,
    skip_validation = redcapAPI::skip_validation
  )
}

be_admin_redact_project_info <- function(project_info) {
  redacted_fields <- c(
    "project_pi_firstname",
    "project_pi_lastname",
    "project_pi_email"
  )

  if (is.data.frame(project_info)) {
    keep <- setdiff(names(project_info), redacted_fields)
    return(project_info[, keep, drop = FALSE])
  }

  if (is.list(project_info)) {
    project_info[redacted_fields] <- NULL
    return(project_info)
  }

  project_info
}

be_admin_collect_schema_snapshot <- function(
  config,
  envir = parent.frame(),
  api = be_admin_redcap_api_functions()
) {
  if (!exists(config$connection_name, envir = envir, inherits = TRUE)) {
    stop(
      sprintf(
        "REDCap connection '%s' was not created in the target environment.",
        config$connection_name
      ),
      call. = FALSE
    )
  }

  rcon <- get(config$connection_name, envir = envir, inherits = TRUE)
  project_info <- api$export_project_info(rcon)
  events <- api$export_events(rcon)
  instruments <- api$export_instruments(rcon)
  field_names <- api$export_field_names(rcon)
  codebook <- api$export_metadata(rcon)

  list(
    project_info = project_info,
    events = events,
    instruments = instruments,
    field_names = field_names,
    codebook = codebook
  )
}

be_admin_write_schema_snapshot <- function(
  config,
  schema_snapshot,
  snapshot_time = Sys.time()
) {
  paths <- be_admin_snapshot_schema_paths(config$shared_root)
  dir.create(paths$schema_dir, recursive = TRUE, showWarnings = FALSE)

  jsonlite::write_json(
    be_admin_redact_project_info(schema_snapshot$project_info),
    paths$project_info,
    auto_unbox = TRUE,
    pretty = TRUE,
    null = "null"
  )
  jsonlite::write_json(
    schema_snapshot$events,
    paths$events,
    auto_unbox = TRUE,
    pretty = TRUE,
    null = "null"
  )
  jsonlite::write_json(
    schema_snapshot$instruments,
    paths$instruments,
    auto_unbox = TRUE,
    pretty = TRUE,
    null = "null"
  )
  jsonlite::write_json(
    schema_snapshot$field_names,
    paths$field_names,
    auto_unbox = TRUE,
    pretty = TRUE,
    null = "null"
  )
  jsonlite::write_json(
    schema_snapshot$codebook,
    paths$codebook,
    auto_unbox = TRUE,
    pretty = TRUE,
    null = "null"
  )

  count_rows <- function(x) {
    if (is.data.frame(x)) {
      return(nrow(x))
    }
    if (is.list(x)) {
      return(length(x))
    }
    length(x)
  }

  metadata <- list(
    source = "redcapAPI",
    snapshot_type = "schema",
    refreshed_at = format(
      as.POSIXct(snapshot_time, tz = "UTC"),
      "%Y-%m-%dT%H:%M:%SZ",
      tz = "UTC"
    ),
    redcap_url = config$redcap_url,
    keyring = config$keyring,
    project_alias = config$project_alias,
    connection_name = config$connection_name,
    files = list(
      project_info = basename(paths$project_info),
      events = basename(paths$events),
      instruments = basename(paths$instruments),
      field_names = basename(paths$field_names),
      codebook = basename(paths$codebook)
    ),
    counts = list(
      project_info = count_rows(schema_snapshot$project_info),
      events = count_rows(schema_snapshot$events),
      instruments = count_rows(schema_snapshot$instruments),
      field_names = count_rows(schema_snapshot$field_names),
      codebook = count_rows(schema_snapshot$codebook)
    )
  )

  jsonlite::write_json(
    metadata,
    paths$metadata,
    auto_unbox = TRUE,
    pretty = TRUE,
    null = "null"
  )

  invisible(list(paths = paths, metadata = metadata))
}

be_admin_collect_records_snapshot <- function(
  config,
  envir = parent.frame(),
  api = be_admin_redcap_api_functions(),
  connection_name = config$connection_name,
  include_labels = TRUE
) {
  if (!exists(connection_name, envir = envir, inherits = TRUE)) {
    stop(
      sprintf(
        "REDCap connection '%s' was not created in the target environment.",
        connection_name
      ),
      call. = FALSE
    )
  }

  rcon <- get(connection_name, envir = envir, inherits = TRUE)

  records_snapshot <- list(
    raw = api$export_records_typed(
      rcon,
      records = if (isTRUE(config$record_probe_only)) {
        config$probe_records
      } else {
        NULL
      },
      cast = api$raw_cast,
      validation = api$skip_validation,
      warn_zero_coded = FALSE
    )
  )

  if (isTRUE(include_labels)) {
    records_snapshot$labels <- api$export_records_typed(
      rcon,
      records = if (isTRUE(config$record_probe_only)) {
        config$probe_records
      } else {
        NULL
      },
      cast = api$default_cast_character,
      validation = api$skip_validation,
      warn_zero_coded = FALSE
    )
  }

  records_snapshot
}

be_copy_snapshot_auxiliary <- function(from, to) {
  dir.create(to, recursive = TRUE, showWarnings = FALSE)
  auxiliary <- list.files(
    from,
    all.files = TRUE,
    no.. = TRUE,
    full.names = TRUE
  )
  auxiliary <- auxiliary[
    !basename(auxiliary) %in% c("raw.csv", "labels.csv", "metadata.json")
  ]
  if (
    length(auxiliary) &&
      !all(file.copy(auxiliary, to, recursive = TRUE, copy.mode = TRUE))
  ) {
    stop("Cannot stage snapshot auxiliary files.", call. = FALSE)
  }
  invisible(to)
}

be_admin_write_records_snapshot <- function(
  config,
  records_snapshot,
  schema_result = NULL,
  snapshot_time = Sys.time(),
  family = "redcap",
  project_alias = config$project_alias,
  connection_name = config$connection_name
) {
  paths <- switch(
    family,
    redcap = be_admin_snapshot_redcap_paths(config$shared_root),
    psg = be_admin_snapshot_psg_paths(config$shared_root),
    stop(sprintf("Unsupported snapshot family: %s", family), call. = FALSE)
  )
  target_dir <- paths$redcap_dir %||% paths$psg_dir
  dir.create(dirname(target_dir), recursive = TRUE, showWarnings = FALSE)
  staged_dir <- tempfile(paste0(".", family, "-"), tmpdir = dirname(target_dir))
  dir.create(staged_dir)
  on.exit(unlink(staged_dir, recursive = TRUE), add = TRUE)
  be_copy_snapshot_auxiliary(target_dir, staged_dir)
  published_paths <- paths
  for (name in c("raw", "labels", "metadata")) {
    if (!is.null(paths[[name]])) {
      paths[[name]] <- file.path(staged_dir, basename(paths[[name]]))
    }
  }

  be_write_csv(records_snapshot$raw, paths$raw)
  if (!is.null(records_snapshot$labels)) {
    be_write_csv(records_snapshot$labels, paths$labels)
  }

  metadata <- list(
    source = "redcapAPI",
    snapshot_type = "records",
    family = family,
    refreshed_at = format(
      as.POSIXct(snapshot_time, tz = "UTC"),
      "%Y-%m-%dT%H:%M:%SZ",
      tz = "UTC"
    ),
    redcap_url = config$redcap_url,
    keyring = config$keyring,
    project_alias = project_alias,
    connection_name = connection_name,
    files = Filter(
      Negate(is.null),
      list(
        raw = basename(paths$raw),
        labels = if (
          !is.null(records_snapshot$labels) && !is.null(paths$labels)
        ) {
          basename(paths$labels)
        } else {
          NULL
        }
      )
    ),
    counts = list(
      raw_rows = nrow(records_snapshot$raw),
      raw_cols = ncol(records_snapshot$raw),
      labels_rows = if (!is.null(records_snapshot$labels)) {
        nrow(records_snapshot$labels)
      } else {
        NULL
      },
      labels_cols = if (!is.null(records_snapshot$labels)) {
        ncol(records_snapshot$labels)
      } else {
        NULL
      }
    ),
    probe = list(
      record_probe_only = isTRUE(config$record_probe_only),
      probe_records = if (isTRUE(config$record_probe_only)) {
        config$probe_records
      } else {
        NULL
      }
    ),
    schema = if (!is.null(schema_result)) {
      list(
        metadata = basename(schema_result$paths$metadata),
        counts = schema_result$metadata$counts
      )
    } else {
      NULL
    }
  )

  jsonlite::write_json(
    metadata,
    paths$metadata,
    auto_unbox = TRUE,
    pretty = TRUE,
    null = "null"
  )

  be_publish_files(staged_dir, target_dir)
  invisible(list(paths = published_paths, metadata = metadata))
}

be_admin_write_snapshot_index <- function(
  config,
  schema_result = NULL,
  records_result = NULL,
  psg_result = NULL,
  snapshot_time = Sys.time()
) {
  index_path <- be_admin_snapshot_index_path(config$shared_root)
  dir.create(dirname(index_path), recursive = TRUE, showWarnings = FALSE)

  index <- list(
    refreshed_at = format(
      as.POSIXct(snapshot_time, tz = "UTC"),
      "%Y-%m-%dT%H:%M:%SZ",
      tz = "UTC"
    ),
    families = c("redcap", "psg"),
    snapshots = list(
      redcap = list(
        metadata = if (!is.null(records_result)) {
          basename(records_result$paths$metadata)
        } else {
          NULL
        },
        schema_metadata = if (!is.null(schema_result)) {
          file.path("schema", basename(schema_result$paths$metadata))
        } else {
          NULL
        }
      ),
      psg = list(
        metadata = if (!is.null(psg_result)) {
          basename(psg_result$paths$metadata)
        } else {
          NULL
        }
      )
    )
  )

  jsonlite::write_json(
    index,
    index_path,
    auto_unbox = TRUE,
    pretty = TRUE,
    null = "null"
  )

  invisible(list(path = index_path, index = index))
}

be_admin_execute_schema_snapshot <- function(
  config,
  envir = parent.frame(),
  api = be_admin_redcap_api_functions(),
  snapshot_time = Sys.time(),
  unlocker = be_admin_unlock_connections
) {
  unlocker(config, envir = envir)
  schema_snapshot <- be_admin_collect_schema_snapshot(
    config = config,
    envir = envir,
    api = api
  )
  be_admin_write_schema_snapshot(
    config = config,
    schema_snapshot = schema_snapshot,
    snapshot_time = snapshot_time
  )
}

be_admin_execute_refresh <- function(
  config,
  envir = parent.frame(),
  api = be_admin_redcap_api_functions(),
  snapshot_time = Sys.time(),
  unlocker = be_admin_unlock_connections,
  psg_unlocker = be_admin_unlock_psg_connection
) {
  dir.create(config$shared_root, recursive = TRUE, showWarnings = FALSE)
  lock <- filelock::lock(
    file.path(config$shared_root, ".snapshot-refresh.lock"),
    timeout = 0
  )
  if (is.null(lock)) {
    stop("Another snapshot refresh is running.", call. = FALSE)
  }
  on.exit(filelock::unlock(lock), add = TRUE)
  staging <- tempfile(".snapshot-refresh-", tmpdir = config$shared_root)
  dir.create(staging)
  on.exit(unlink(staging, recursive = TRUE), add = TRUE)
  write_config <- config
  write_config$shared_root <- staging
  if (!isTRUE(config$schema_snapshot_only)) {
    for (family in c("redcap", "psg")) {
      be_copy_snapshot_auxiliary(
        file.path(config$shared_root, "snapshots", family),
        file.path(staging, "snapshots", family)
      )
    }
  }
  unlocker(config, envir = envir)
  psg_unlocker(config, envir = envir)

  schema_snapshot <- be_admin_collect_schema_snapshot(
    config = config,
    envir = envir,
    api = api
  )
  schema_result <- be_admin_write_schema_snapshot(
    config = write_config,
    schema_snapshot = schema_snapshot,
    snapshot_time = snapshot_time
  )

  records_result <- NULL
  psg_result <- NULL
  if (!isTRUE(config$schema_snapshot_only)) {
    records_snapshot <- be_admin_collect_records_snapshot(
      config = config,
      envir = envir,
      api = api,
      connection_name = config$connection_name,
      include_labels = TRUE
    )
    records_result <- be_admin_write_records_snapshot(
      config = write_config,
      records_snapshot = records_snapshot,
      schema_result = schema_result,
      snapshot_time = snapshot_time,
      family = "redcap",
      project_alias = config$project_alias,
      connection_name = config$connection_name
    )
    psg_snapshot <- be_admin_collect_records_snapshot(
      config = config,
      envir = envir,
      api = api,
      connection_name = config$psg_connection_name,
      include_labels = FALSE
    )
    psg_result <- be_admin_write_records_snapshot(
      config = write_config,
      records_snapshot = psg_snapshot,
      snapshot_time = snapshot_time,
      family = "psg",
      project_alias = config$psg_project_alias,
      connection_name = config$psg_connection_name
    )
  }

  index_result <- be_admin_write_snapshot_index(
    config = write_config,
    schema_result = schema_result,
    records_result = records_result,
    psg_result = psg_result,
    snapshot_time = snapshot_time
  )
  components <- c(
    if (isTRUE(config$schema_snapshot_only)) {
      "redcap/schema"
    } else {
      c("redcap", "psg")
    },
    "sidecars/snapshot-index.json"
  )
  be_publish_files(
    file.path(staging, "snapshots", components),
    file.path(config$shared_root, "snapshots", components)
  )
  published_path <- function(path) {
    paste0(config$shared_root, substring(path, nchar(staging) + 1L))
  }
  schema_result$paths <- lapply(schema_result$paths, published_path)
  if (!is.null(records_result)) {
    records_result$paths <- lapply(records_result$paths, published_path)
  }
  if (!is.null(psg_result)) {
    psg_result$paths <- lapply(psg_result$paths, published_path)
  }
  index_result$path <- published_path(index_result$path)

  invisible(list(
    schema = schema_result,
    records = records_result,
    psg = psg_result,
    snapshot_index = index_result
  ))
}
