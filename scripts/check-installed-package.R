#!/usr/bin/env Rscript
# Run from the repository root. --benchmark uses a wider 300-person fixture
# and compares 1/2/4 workers. All libraries, data and caches are temporary.
main <- function() {
  repo_root <- normalizePath(getwd(), winslash = "/", mustWork = TRUE)
  stopifnot(file.exists(file.path(repo_root, "DESCRIPTION")))
  benchmark <- "--benchmark" %in% commandArgs(trailingOnly = TRUE)
  workspace <- tempfile("bach-installed-check-")
  dir.create(workspace)
  on.exit(unlink(workspace, recursive = TRUE), add = TRUE)
  library_path <- file.path(workspace, "library")
  dir.create(library_path)
  # Install only the release whitelist, never local data/ or ignored exports.
  release_tools <- new.env(parent = globalenv())
  for (path in sort(list.files(
    file.path(repo_root, "R"),
    pattern = "[.]R$",
    full.names = TRUE
  ))) {
    sys.source(path, envir = release_tools)
  }
  source_bundle <- file.path(workspace, "source")
  release_tools$be_stage_shared_app(
    source_bundle,
    repo_root,
    build_id = "installed-check",
    include_side_data = FALSE
  )
  callr::rcmd(
    "INSTALL",
    c(
      "--no-multiarch",
      paste0("--library=", library_path),
      file.path(source_bundle, "app")
    ),
    show = TRUE,
    fail_on_status = TRUE
  )
  libraries <- c(library_path, .libPaths())
  shape <- callr::r(
    function(repo_root, root, benchmark) {
      Sys.unsetenv(grep("^BACH_", names(Sys.getenv()), value = TRUE))
      source(file.path(repo_root, "scripts", "support", "synthetic_export.R"))
      be_synthetic_export_share(
        root,
        repo_root,
        asNamespace("bachExporter"),
        participants = if (benchmark) 300L else 20L,
        repeats = if (benchmark) 5L else 2L,
        width = if (benchmark) 200L else 20L
      )
    },
    args = list(
      repo_root = repo_root,
      root = file.path(workspace, "share"),
      benchmark = benchmark
    ),
    libpath = libraries,
    system_profile = FALSE,
    user_profile = FALSE
  )
  results <- lapply(
    if (benchmark) c(1L, 2L, 4L) else c(1L, 2L),
    function(workers) {
      callr::r(
        function(workspace, workers) {
          Sys.unsetenv(c(
            "TESTTHAT",
            grep("^BACH_", names(Sys.getenv()), value = TRUE)
          ))
          # No project sources or global helper definitions are available here.
          setwd(workspace)
          api <- asNamespace("bachExporter")
          options(
            warn = 2,
            bachExporter.parallel_workers = workers,
            bachExporter.local_cache_dir = file.path(
              workspace,
              paste0("cache-", workers)
            ),
            bachExporter.local_data_dir = file.path(
              workspace,
              paste0("data-", workers)
            ),
            bachExporter.local_config_dir = file.path(workspace, "config")
          )
          if (workers > 1L) {
            stopifnot(api$be_export_pipeline_uses_crew(workers))
          }
          root <- file.path(workspace, "share")
          spec <- api$be_default_export_spec(root)
          spec$domains <- c(
            "participants",
            "participant_screening",
            "demographics",
            "ses",
            "aria",
            "mmse",
            "moca",
            "psqi",
            "olfactory",
            "cesd",
            "medications",
            "biomarkers",
            "psg_summary"
          )
          spec$cohort$years <- c("baseline", "year2")
          spec$output$path <- file.path(
            workspace,
            paste0("result-", workers, ".csv")
          )
          before_threads <- data.table::getDTthreads()
          gc(reset = TRUE)
          cold <- system.time(
            result <- bachExporter::run_export(spec, parallel_workers = workers)
          )[["elapsed"]]
          first <- api$be_read_csv(result$output)
          warm <- system.time(
            result <- bachExporter::run_export(spec, parallel_workers = workers)
          )[["elapsed"]]
          second <- api$be_read_csv(result$output)
          stopifnot(
            identical(first, second),
            data.table::getDTthreads() == before_threads
          )
          stopifnot(
            all(first$olfactory_pen1 == "Correct"),
            all(first$sex %in% c("Male", "Female"))
          )
          store <- api$be_targets_store_path(file.path(
            api$be_local_targets_dir("synthetic-check", root),
            "export-pipeline"
          ))
          metadata <- targets::tar_meta(
            fields = c(name, bytes, seconds),
            store = store
          )
          largest <- metadata[order(metadata$bytes, decreasing = TRUE), ]
          summary <- data.frame(
            workers = workers,
            cold_seconds = cold,
            warm_seconds = warm,
            parent_heap_max_mb = sum(gc()[, 6]),
            serialized_bytes = sum(metadata$bytes, na.rm = TRUE)
          )
          # Exercise the installed-package branch of the production job API,
          # including inherited worker configuration and a genuinely cold store.
          options(
            bachExporter.local_cache_dir = file.path(
              workspace,
              paste0("job-cache-", workers)
            )
          )
          job_spec <- spec
          job_spec$output$path <- file.path(
            workspace,
            paste0("job-result-", workers, ".csv")
          )
          job <- api$be_start_export_job(job_spec, timeout_seconds = 120)
          on.exit(job$cleanup(), add = TRUE)
          messages <- character()
          repeat {
            polled <- job$poll()
            messages <- c(messages, polled$lines)
            if (isTRUE(polled$done)) {
              break
            }
            Sys.sleep(0.05)
          }
          if (inherits(polled$result, "error")) {
            stop(polled$result)
          }
          stopifnot(
            identical(first, api$be_read_csv(polled$result$output)),
            !any(grepl("Retrying in serial", messages, fixed = TRUE)),
            any(grepl(
              if (workers > 1L) "pipeline with crew" else "pipeline in serial",
              messages,
              fixed = TRUE
            ))
          )
          list(
            data = first,
            summary = summary,
            largest_targets = utils::head(largest, 5L)
          )
        },
        args = list(workspace = workspace, workers = workers),
        libpath = libraries,
        system_profile = FALSE,
        user_profile = FALSE,
        show = TRUE,
        timeout = 300
      )
    }
  )
  for (result in results) {
    stopifnot(identical(result$data, results[[1]]$data))
  }
  cat(
    "Installed package: serial/warm-cache/crew/background-job equivalence PASS\n"
  )
  cat("Synthetic input:", shape$rows, "rows x", shape$columns, "columns\n")
  print(do.call(rbind, lapply(results, `[[`, "summary")), row.names = FALSE)
  cat("Heap figures cover the main R process, not aggregate crew memory.\n")
  cat("Largest serialized targets (serial run):\n")
  print(results[[1]]$largest_targets)
}
main()
