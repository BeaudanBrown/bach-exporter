test_that("parallel histories append complete JSON records without interleaving", {
  root <- tempfile("history-concurrency-")
  dir.create(root)
  on.exit(unlink(root, recursive = TRUE))
  source_root <- normalizePath("../../R")
  path <- file.path(root, "history.jsonl")
  workers <- lapply(c("first", "second"), function(tag) {
    callr::r_bg(
      function(source_root, path, tag) {
        source(file.path(source_root, "paths.R"))
        source(file.path(source_root, "export_history.R"))
        for (index in seq_len(20L)) {
          be_append_export_history_record(
            list(run_id = paste(tag, index), detail = strrep("x", 20000L)),
            history_path = path
          )
        }
      },
      args = list(source_root = source_root, path = path, tag = tag),
      user_profile = FALSE
    )
  })
  on.exit(lapply(workers, function(worker) worker$kill()), add = TRUE)
  for (worker in workers) {
    worker$wait(timeout = 20000)
    worker$get_result()
  }
  lines <- readLines(path)
  expect_length(lines, 40L)
  records <- lapply(lines, jsonlite::fromJSON)
  expect_length(unique(vapply(records, `[[`, character(1), "run_id")), 40L)
  expect_true(all(vapply(
    records,
    function(record) nchar(record$detail) == 20000L,
    logical(1)
  )))
})
