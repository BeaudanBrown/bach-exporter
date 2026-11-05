# Preserve each value column's type, and make both collision policy and column
# ordering explicit rather than accepting dcast's implicit count aggregation.
be_pivot_named_columns <- function(
  df,
  keys,
  column,
  values,
  levels = unique(df[[column]])
) {
  table <- data.table::as.data.table(df)
  if (anyDuplicated(table, by = c(keys, column))) {
    stop("Duplicate wide-output column identity.", call. = FALSE)
  }
  formula <- stats::as.formula(paste(
    paste(keys, collapse = " + "),
    "~",
    column
  ))
  wide <- data.table::dcast(table, formula, value.var = values)
  if (length(values) == 1L) {
    old <- setdiff(names(wide), keys)
    data.table::setnames(wide, old, paste(values, old, sep = "_"))
  }
  columns <- unlist(
    lapply(levels, function(level) paste(values, level, sep = "_")),
    use.names = FALSE
  )
  data.table::setcolorder(wide, c(keys, columns))
  wide
}

# Repeat slots use each record's integer instance, falling back to its position
# within the event. Legacy medication exports resolve slot collisions with the
# last record (including missing values), not first-nonempty aggregation.
be_pivot_repeat_rows <- function(
  df,
  keys,
  values,
  prefix,
  duplicate_policy,
  key_order = NULL
) {
  if (!nrow(df) || !length(values)) {
    return(be_unique_key_rows(df, keys))
  }
  table <- data.table::copy(data.table::as.data.table(df))
  table[,
    .slot := {
      instance <- suppressWarnings(as.integer(repeat_instance))
      missing <- is.na(instance)
      instance[missing] <- seq_len(.N)[missing]
      instance
    },
    by = keys
  ]
  order_keys <- rev(keys)
  if (!is.null(key_order)) {
    data.table::set(
      table,
      j = ".key_order",
      value = be_match_key_rows(table, key_order, keys)
    )
    order_keys <- ".key_order"
  }
  data.table::setorderv(table, c(order_keys, ".slot"), na.last = TRUE)
  slot_keys <- c(keys, ".slot")
  if (anyDuplicated(table, by = slot_keys)) {
    if (!identical(duplicate_policy, "last")) {
      stop("Duplicate repeating-record slot.", call. = FALSE)
    }
    table <- unique(table, by = slot_keys, fromLast = TRUE)
  }
  slots <- sprintf(paste0(prefix, "_%02d"), table$.slot)
  data.table::set(table, j = ".slot", value = slots)
  wide <- be_pivot_named_columns(table, keys, ".slot", values)
  data.table::setorderv(wide, rev(keys), na.last = TRUE)
  as.data.frame(wide)
}
