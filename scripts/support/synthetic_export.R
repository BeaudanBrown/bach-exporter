# Deliberately artificial records only. Shared by installed-package verification
# and performance experiments; never reads participant snapshots or exclusions.
be_synthetic_export_share <- function(
  root,
  repo_root,
  api,
  participants = 20L,
  repeats = 2L,
  width = 20L
) {
  api$be_stage_shared_app(
    output_root = root,
    repo_root = repo_root,
    build_id = "synthetic-check",
    include_side_data = FALSE
  )
  grid <- expand.grid(
    id = seq_len(participants),
    repeat_id = 0:repeats,
    event = c("Baseline", "Year 2"),
    stringsAsFactors = FALSE
  )
  raw <- data.frame(
    idno = sprintf("BACH%03d", grid$id),
    redcap_event_name = grid$event,
    redcap_repeat_instrument = ifelse(
      grid$repeat_id == 0,
      NA,
      ifelse(grid$event == "Baseline", "medications", "medication_follow_2")
    ),
    redcap_repeat_instance = ifelse(
      grid$repeat_id == 0,
      NA_integer_,
      grid$repeat_id
    ),
    age = 60L + grid$id %% 30L,
    sex = 1L + grid$id %% 2L,
    pp_date = "2026-01-01",
    current_postcode = "3000",
    postcode_longest = "3000",
    olfactory_pen1 = ifelse(grid$repeat_id == 0, 1L, 2L),
    mmse_total = 28L,
    psqi_slp_qual = 1L,
    moca_total = 26L,
    cesd_total = 4L,
    med_atc = ifelse(grid$repeat_id > 0, "N05CD01", NA),
    med_name = "synthetic medicine",
    mh_follow_meds_atc_v2 = ifelse(grid$repeat_id > 0, "C09AA05", NA),
    stringsAsFactors = FALSE
  )
  for (index in seq_len(width)) {
    raw[[paste0("synthetic_measure_", index)]] <- (seq_len(nrow(raw)) +
      index) %%
      100L
  }
  for (family in c("redcap", "psg", "biomarkers")) {
    dir.create(
      file.path(root, "snapshots", family),
      recursive = TRUE,
      showWarnings = FALSE
    )
  }
  api$be_write_csv(raw, api$be_snapshot_file_path(root, "redcap", "raw.csv"))
  labels <- raw[nrow(raw):1, ]
  labels$sex <- ifelse(labels$sex == 1, "Male", "Female")
  labels$olfactory_pen1 <- ifelse(
    labels$olfactory_pen1 == 1,
    "Correct",
    "Incorrect"
  )
  api$be_write_csv(
    labels,
    api$be_snapshot_file_path(root, "redcap", "labels.csv")
  )
  api$be_write_csv(
    data.frame(
      idno = sprintf("BACH%03d", seq_len(participants)),
      psg_tot_sleep_time = 400L
    ),
    api$be_snapshot_file_path(root, "psg", "raw.csv")
  )
  biomarkers <- expand.grid(
    subject_id = sprintf("%03d", seq_len(participants)),
    sampletype = c("csf", "plasma"),
    stringsAsFactors = FALSE
  )
  biomarkers$AB40_mean_conc <- 100
  biomarkers$AB42_mean_conc <- 10
  api$be_write_csv(
    biomarkers,
    api$be_snapshot_file_path(root, "biomarkers", "raw.csv")
  )
  for (family in c("redcap", "psg", "biomarkers")) {
    jsonlite::write_json(
      list(source = "synthetic", refreshed_at = "2026-01-01T00:00:00Z"),
      api$be_snapshot_file_path(root, family, "metadata.json"),
      auto_unbox = TRUE
    )
  }
  dir.create(file.path(root, "side-data"), showWarnings = FALSE)
  api$be_write_csv(
    data.frame(
      POA_CODE_2016 = "3000",
      MB_CODE_2016 = "M1",
      decile_aus = 9,
      percentile_aus = 90,
      decile_state = 8,
      percentile_state = 80
    ),
    file.path(root, "side-data", "absdf.csv")
  )
  api$be_write_csv(
    data.frame(
      MB_CODE_2016 = "M1",
      RA_NAME_2016 = "Major Cities of Australia",
      STATE_NAME_2016 = "Victoria"
    ),
    file.path(root, "side-data", "RA_2016_AUST.csv")
  )
  list(rows = nrow(raw), columns = ncol(raw))
}
