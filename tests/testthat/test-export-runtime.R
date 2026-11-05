test_that("another process cannot overwrite a live targets store", {
  path <- tempfile("export-lock-")
  ready <- tempfile("export-lock-ready-")
  worker <- callr::r_bg(
    function(path, ready) {
      lock <- filelock::lock(path)
      on.exit(filelock::unlock(lock))
      file.create(ready)
      Sys.sleep(30)
    },
    args = list(path = path, ready = ready)
  )
  on.exit({
    worker$kill()
    unlink(c(path, ready))
  })
  for (attempt in seq_len(100L)) {
    if (file.exists(ready)) {
      break
    }
    Sys.sleep(0.05)
  }
  expect_true(file.exists(ready))
  expect_error(be_acquire_export_lock(path), "Another export")
  worker$kill()
  worker$wait(5000)
  lock <- be_acquire_export_lock(path)
  expect_false(is.null(lock))
  filelock::unlock(lock)
})

test_that("thread limits are inherited by fresh workers and restored locally", {
  before <- data.table::getDTthreads()
  before_env <- Sys.getenv("R_DATATABLE_NUM_THREADS", unset = NA_character_)
  restore <- be_export_thread_budget()
  on.exit(restore())
  expect_equal(data.table::getDTthreads(), 1L)
  expect_equal(callr::r(function() data.table::getDTthreads()), 1L)
  restore()
  expect_equal(data.table::getDTthreads(), before)
  expect_identical(
    Sys.getenv("R_DATATABLE_NUM_THREADS", unset = NA_character_),
    before_env
  )
})
