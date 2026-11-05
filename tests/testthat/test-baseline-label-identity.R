make_reordered_baseline_share <- function() {
  root <- be_test_export_share()
  raw <- utils::read.csv(be_snapshot_file_path(root, "redcap", "raw.csv"))
  raw$race <- c(1, 2)
  raw$highest_education <- c(1, 2)
  repeat_rows <- raw[c(1, 1), ]
  fields <- setdiff(
    names(raw),
    c(
      "idno",
      "redcap_event_name",
      "redcap_repeat_instrument",
      "redcap_repeat_instance"
    )
  )
  repeat_rows[, fields] <- NA
  repeat_rows$redcap_repeat_instrument <- "medications"
  repeat_rows$redcap_repeat_instance <- 1:2
  annual <- raw[1, ]
  annual$redcap_event_name <- "Year 2"
  annual[, fields] <- NA
  raw <- rbind(raw, repeat_rows, annual)
  labels <- raw[nrow(raw):1, ]
  labels$sex <- ifelse(
    labels$sex == 1,
    "Male",
    ifelse(labels$sex == 2, "Female", NA)
  )
  labels$race <- ifelse(
    labels$race == 1,
    "First group",
    ifelse(labels$race == 2, "Second group", NA)
  )
  labels$highest_education <- ifelse(
    labels$highest_education == 1,
    "School",
    ifelse(labels$highest_education == 2, "University", NA)
  )
  utils::write.csv(
    raw,
    be_snapshot_file_path(root, "redcap", "raw.csv"),
    row.names = FALSE
  )
  utils::write.csv(
    labels,
    be_snapshot_file_path(root, "redcap", "labels.csv"),
    row.names = FALSE
  )
  root
}

test_that("baseline labels use original records rather than manufactured reduced identities", {
  root <- make_reordered_baseline_share()
  on.exit(unlink(root, recursive = TRUE))
  spec <- be_default_export_spec(root)
  spec$domains <- c("participants", "demographics", "participant_screening")
  spec$cohort$years <- "baseline"
  spec$output$path <- file.path(root, "baseline.csv")
  output <- be_test_read_export(spec)$data
  expect_equal(output$race, c("First group", "Second group"))
  expect_equal(output$education, c("School", "University"))
  expect_equal(output$education_highest, c("School", "University"))
})

test_that("carried baseline categories remain named when only follow-up years are selected", {
  root <- make_reordered_baseline_share()
  on.exit(unlink(root, recursive = TRUE))
  spec <- be_default_export_spec(root)
  spec$domains <- c("participants", "participant_screening")
  spec$cohort$years <- "year2"
  spec$output$path <- file.path(root, "annual.csv")
  output <- be_test_read_export(spec)$data
  expect_equal(output$participant_id, "001")
  expect_equal(output$sex, "Male")
  expect_equal(output$education, "School")
  expect_equal(output$education_highest, "School")
})

test_that("education labels follow raw source priority without mutating either view", {
  raw <- data.frame(
    participant_id = c("001", "001", "002"),
    event_name = "Baseline",
    year = "baseline",
    redcap_repeat_instance = c(NA, 1, NA),
    education = c(NA, 2, NA),
    highest_education = c(1, NA, 2)
  )
  labels <- raw[3:1, ]
  labels$education <- c(NA, "Primary source", NA)
  labels$highest_education <- c("Fallback source", NA, "Not used")
  before <- list(raw = raw, labels = labels)
  sources <- be_baseline_label_sources(raw, labels)
  output <- be_apply_participant_labels(
    be_baseline_demographics(raw),
    sources$raw,
    sources$labels,
    source_fields = c(education = "education")
  )
  expect_equal(output$education, c("Primary source", "Fallback source"))
  expect_identical(list(raw = raw, labels = labels), before)
})

test_that("a scaffold with no session dates still finalizes successfully", {
  output <- data.frame(
    participant_id = "001",
    event_name = "Year 2",
    year = "year2",
    age = 70
  )
  scaffold <- data.frame(
    participant_id = "001",
    event_name = "Year 2",
    year = "year2",
    subject_id = "001",
    session = "Year 2"
  )
  result <- be_finalize_export_output(output, scaffold)
  expect_equal(result$subject_id, "001")
  expect_false("session_date" %in% names(result))
})
