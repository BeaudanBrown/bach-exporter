# CSV parsing uses data.table, with explicit identity types and legacy scalar
# conversion (dates remain text; blank strings and NA retain CSV semantics).
be_read_csv <- function(path, col_classes = NULL) {
  table <- data.table::fread(
    file = path,
    header = TRUE,
    blank.lines.skip = TRUE,
    strip.white = FALSE,
    colClasses = "character",
    na.strings = "NA",
    check.names = FALSE
  )
  # fread currently retains CSV-escaped doubled quotes. Use the reference CSV
  # parser only for quoted payloads, rather than corrupting researcher text by
  # blindly unescaping strings (which would damage unquoted literal quotes).
  if (
    any(grepl('"', names(table), fixed = TRUE)) ||
      any(vapply(
        table,
        function(values) any(grepl('"', values, fixed = TRUE)),
        logical(1)
      ))
  ) {
    table <- data.table::as.data.table(utils::read.csv(
      path,
      colClasses = "character",
      check.names = FALSE,
      stringsAsFactors = FALSE
    ))
  }
  identities <- c(
    "idno",
    "record_id",
    "participant_id",
    "study_id",
    "subject_id",
    "Sample ID",
    "Sample.ID",
    "ID",
    "current_postcode",
    "postcode_longest",
    "POA_CODE_2016",
    "MB_CODE_2016"
  )
  text_columns <- union(
    identities,
    names(col_classes)[col_classes == "character"]
  )
  for (column in setdiff(names(table), text_columns)) {
    data.table::set(
      table,
      j = column,
      value = utils::type.convert(
        table[[column]],
        as.is = TRUE,
        na.strings = "NA"
      )
    )
  }
  as.data.frame(table)
}

# Explicit graph values, not tables hidden inside attributes of another table.
# Scalar preparation/filter markers are retained for legacy builder adapters.
be_mark_reduced_rows <- function(df, keys) {
  attr(df, "bach_reduced_keys") <- keys
  be_mark_prepared_redcap_snapshot(df)
}

be_export_reduced_rows <- function(df, keys) {
  be_mark_filtered_redcap_years(
    be_mark_reduced_rows(be_reduce_redcap_rows(df, keys), keys),
    be_filtered_redcap_years(df)
  )
}

be_write_csv <- function(table, path) {
  data.table::fwrite(
    data.table::as.data.table(table),
    path,
    na = "NA",
    quote = TRUE
  )
  invisible(path)
}

# Match compound keys without encoding rows into delimiter-separated strings.
# Neither input is mutated; result order always follows `rows`.
be_match_key_rows <- function(rows, lookup, keys) {
  data.table::as.data.table(lookup)[
    data.table::as.data.table(rows),
    on = keys,
    which = TRUE,
    mult = "first"
  ]
}

be_label_record_keys <- function(df, keys) {
  out <- data.table::as.data.table(df[, keys, drop = FALSE])
  for (column in keys) {
    values <- as.character(out[[column]])
    if (identical(column, "redcap_repeat_instrument")) {
      values <- gsub("[^a-z0-9]", "", tolower(values))
      values[values == "medicationfollow2"] <- "medicationfollow"
    }
    if (column %in% c("redcap_repeat_instrument", "redcap_repeat_instance")) {
      values[is.na(values) | !nzchar(trimws(values))] <- ""
    }
    data.table::set(out, j = column, value = values)
  }
  out
}
