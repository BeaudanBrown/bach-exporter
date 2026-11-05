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
