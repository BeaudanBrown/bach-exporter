# Lock files intentionally remain after release: unlinking a live lock path can
# let two processes lock different inodes for the same targets store.
be_acquire_export_lock <- function(path, timeout = 0) {
  dir.create(dirname(path), recursive = TRUE, showWarnings = FALSE)
  lock <- filelock::lock(path, timeout = timeout)
  if (is.null(lock)) {
    stop(
      "Another export is using this local cache. Retry when it finishes.",
      call. = FALSE
    )
  }
  lock
}

# One data.table thread per target worker. Explicit crew workers provide the
# parallelism; nested OpenMP teams multiply memory/CPU demand unnecessarily.
be_export_thread_budget <- function() {
  old_threads <- data.table::getDTthreads()
  old_env <- Sys.getenv("R_DATATABLE_NUM_THREADS", unset = NA_character_)
  data.table::setDTthreads(1L)
  Sys.setenv(R_DATATABLE_NUM_THREADS = "1")
  function() {
    if (is.na(old_env)) {
      Sys.unsetenv("R_DATATABLE_NUM_THREADS")
    } else {
      Sys.setenv(R_DATATABLE_NUM_THREADS = old_env)
    }
    data.table::setDTthreads(old_threads)
  }
}
