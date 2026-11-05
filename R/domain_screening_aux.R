be_build_screening_field <- function(redcap_df, field, years = NULL) {
  rows <- be_filter_years(be_redcap_domain_input(redcap_df, years), "baseline")
  if (!field %in% names(rows) || !nrow(rows)) {
    return(data.frame(participant_id = character(), stringsAsFactors = FALSE))
  }
  fields <- c(be_event_key_columns(), field)
  be_drop_empty_columns(be_reduce_redcap_rows(
    rows[, fields, drop = FALSE],
    "participant_id"
  ))
}

be_build_mri_screening_domain <- function(redcap_df, years = NULL) {
  be_build_screening_field(redcap_df, "handedness", years)
}

be_build_lp_screening_domain <- function(redcap_df, years = NULL) {
  be_build_screening_field(redcap_df, "lp_interest", years)
}
