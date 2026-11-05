# Worker messages are newline-delimited JSON strings. Ignore an incomplete last
# write rather than displaying or counting a partially written log entry.
be_read_export_job_messages <- function(path) {
  if (!file.exists(path)) {
    return(character())
  }
  bytes <- readBin(path, "raw", n = file.info(path)$size)
  ends <- which(bytes == as.raw(10L))
  if (!length(ends)) {
    return(character())
  }
  lines <- strsplit(
    rawToChar(bytes[seq_len(tail(ends, 1L))]),
    "\n",
    fixed = TRUE
  )[[1]]
  vapply(lines, jsonlite::fromJSON, character(1), USE.NAMES = FALSE)
}

be_start_export_job <- function(
  spec,
  parallel_workers = be_default_export_parallel_workers(),
  timeout_seconds = getOption("bachExporter.export_timeout_seconds", 1200)
) {
  if (
    length(timeout_seconds) != 1L ||
      !is.finite(timeout_seconds) ||
      timeout_seconds <= 0
  ) {
    stop("Export timeout must be a positive number of seconds.", call. = FALSE)
  }
  directory <- tempfile("job-", tmpdir = be_local_log_dir())
  dir.create(directory)
  messages <- file.path(directory, "messages.jsonl")
  runtime_options <- list(
    bachExporter.local_cache_dir = be_local_cache_dir(),
    bachExporter.local_config_dir = be_local_config_dir(),
    bachExporter.local_data_dir = be_local_data_dir(),
    bachExporter.active_release = getOption("bachExporter.active_release", NULL)
  )
  use_package <- isNamespace(environment(run_export))
  source_root <- be_resolve_export_project_root()
  started <- Sys.time()
  created <- FALSE
  on.exit(if (!created) unlink(directory, recursive = TRUE), add = TRUE)
  process <- callr::r_bg(
    function(
      spec,
      workers,
      runtime_options,
      use_package,
      source_root,
      working_directory,
      messages
    ) {
      Sys.unsetenv(c(
        "TESTTHAT",
        grep("^BACH_", names(Sys.getenv()), value = TRUE)
      ))
      options(runtime_options)
      setwd(working_directory)
      api <- if (use_package) {
        asNamespace("bachExporter")
      } else {
        for (path in sort(list.files(
          file.path(source_root, "R"),
          pattern = "[.]R$",
          full.names = TRUE
        ))) {
          sys.source(path, envir = globalenv())
        }
        globalenv()
      }
      formatter <- get("be_format_export_log_entry", envir = api)
      callback <- function(entry, log_path) {
        cat(
          jsonlite::toJSON(formatter(entry), auto_unbox = TRUE),
          "\n",
          file = messages,
          append = TRUE,
          sep = ""
        )
      }
      get("run_export", envir = api)(
        spec,
        refresh_mode = "auto",
        parallel_workers = workers,
        log_callback = callback
      )
    },
    args = list(
      spec = spec,
      workers = parallel_workers,
      runtime_options = runtime_options,
      use_package = use_package,
      source_root = source_root,
      working_directory = getwd(),
      messages = messages
    ),
    libpath = .libPaths(),
    user_profile = FALSE,
    system_profile = FALSE,
    stdout = file.path(directory, "stdout.log"),
    stderr = file.path(directory, "stderr.log"),
    supervise = TRUE,
    cleanup_tree = TRUE
  )
  seen <- 0L
  terminal <- NULL
  cleanup <- function() {
    if (process$is_alive()) {
      terminal <<- simpleError("Export cancelled.")
      try(process$interrupt(), silent = TRUE)
      process$wait(timeout = 500)
      if (process$is_alive()) {
        process$kill_tree()
      }
      process$wait(timeout = 5000)
    }
    unlink(directory, recursive = TRUE)
    invisible(NULL)
  }
  poll <- function() {
    if (!is.null(terminal)) {
      return(list(done = TRUE, lines = character(), result = terminal))
    }
    lines <- be_read_export_job_messages(messages)
    fresh <- if (length(lines) > seen) {
      lines[seq.int(seen + 1L, length(lines))]
    } else {
      character()
    }
    seen <<- length(lines)
    if (
      process$is_alive() &&
        as.numeric(difftime(Sys.time(), started, units = "secs")) >
          timeout_seconds
    ) {
      cleanup()
      terminal <<- simpleError(
        "Export timed out. Retry with fewer domains or ask the administrator to inspect the export log."
      )
      return(list(done = TRUE, lines = fresh, result = terminal))
    }
    if (process$is_alive()) {
      return(list(done = FALSE, lines = fresh))
    }
    terminal <<- tryCatch(process$get_result(), error = function(error) error)
    list(done = TRUE, lines = fresh, result = terminal)
  }
  created <- TRUE
  list(
    poll = poll,
    cancel = cleanup,
    cleanup = cleanup,
    pid = process$get_pid(),
    is_alive = process$is_alive
  )
}
