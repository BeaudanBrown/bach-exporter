test_that("job messages ignore partial records and preserve escaped text", {
  path <- tempfile("job-messages-")
  on.exit(unlink(path))
  cat('"first\\nline"\n"partial', file = path)
  expect_equal(be_read_export_job_messages(path), "first\nline")
  cat(' record"\n', file = path, append = TRUE)
  expect_equal(
    be_read_export_job_messages(path),
    c("first\nline", "partial record")
  )
})

test_that("Shiny stays busy without blocking and ignores duplicate export requests", {
  state <- new.env(parent = emptyenv())
  state$started <- 0L
  state$done <- FALSE
  state$cleaned <- FALSE
  starter <- function(spec, parallel_workers) {
    state$started <- state$started + 1L
    state$spec <- spec
    list(
      poll = function() {
        list(
          done = state$done,
          lines = character(),
          result = list(output = "synthetic.csv")
        )
      },
      cleanup = function() state$cleaned <- TRUE,
      cancel = function() NULL
    )
  }
  shiny::testServer(
    be_app_server(
      shared_root = "/synthetic",
      job_starter = starter,
      notification_runner = function(...) NULL
    ),
    {
      session$setInputs(
        years = "baseline",
        participant_ids = "",
        cat_labels = "named",
        output_path = "synthetic.csv",
        run_export_btn = 1
      )
      expect_equal(state$started, 1L)
      expect_false(is.null(output$export_busy_banner))
      session$setInputs(participant_ids = "001", run_export_btn = 2)
      expect_equal(state$started, 1L)
      expect_equal(state$spec$cohort$participant_ids, "")
      expect_match(output$status_log, "already running")
      state$done <- TRUE
      session$elapse(150)
      session$flushReact()
      expect_true(state$cleaned)
      expect_null(output$export_busy_banner)
      expect_equal(output$status_log, "Export completed: synthetic.csv")
    }
  )
})

test_that("session shutdown cancels its own job and worker errors restore idle state", {
  cancelled <- FALSE
  starter <- function(...) {
    list(
      poll = function() list(done = FALSE, lines = character()),
      cleanup = function() NULL,
      cancel = function() cancelled <<- TRUE
    )
  }
  shiny::testServer(
    be_app_server(shared_root = "/synthetic", job_starter = starter),
    {
      session$setInputs(run_export_btn = 1)
      session$close()
      expect_true(cancelled)
    }
  )
  starter <- function(...) {
    list(
      poll = function() {
        list(
          done = TRUE,
          lines = "failed",
          result = simpleError("synthetic failure")
        )
      },
      cleanup = function() NULL,
      cancel = function() NULL
    )
  }
  shiny::testServer(
    be_app_server(
      shared_root = "/synthetic",
      job_starter = starter,
      notification_runner = function(...) NULL
    ),
    {
      session$setInputs(run_export_btn = 1)
      expect_null(output$export_busy_banner)
      expect_match(output$status_log, "synthetic failure")
      expect_false(is.null(output$export_error_banner))
    }
  )
})

test_that("a real background export runs in another process and publishes its result", {
  root <- be_test_export_share()
  on.exit(unlink(root, recursive = TRUE))
  spec <- be_default_export_spec(root)
  spec$domains <- "participants"
  spec$output$path <- file.path(root, "background.csv")
  job <- be_start_export_job(spec, timeout_seconds = 120)
  on.exit(job$cleanup(), add = TRUE)
  expect_false(identical(job$pid, Sys.getpid()))
  lines <- character()
  for (attempt in seq_len(2400L)) {
    update <- job$poll()
    lines <- c(lines, update$lines)
    if (update$done) {
      break
    }
    Sys.sleep(0.05)
  }
  expect_true(update$done)
  if (inherits(update$result, "error")) {
    stop(update$result)
  }
  expect_true(file.exists(update$result$output))
  expect_true(any(grepl("Export started", lines)))
  result <- utils::read.csv(update$result$output)
  expect_equal(result$age, c(70, 71))
})
