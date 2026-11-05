be_domain_registry <- function() {
  data.table::rbindlist(lapply(be_domain_catalog(), function(entry) {
    list(label = entry$label, id = entry$id, group = entry$group)
  })) |>
    as.data.frame()
}

be_domain_choices <- function() {
  registry <- be_domain_registry()
  stats::setNames(registry$id, registry$label)
}

be_domain_ids <- function() {
  be_domain_registry()$id
}

be_domain_group_slug <- function(group) {
  gsub("_+", "_", gsub("[^a-z0-9]+", "_", tolower(group)))
}

be_domain_group_input_id <- function(group) {
  paste0("domains_", be_domain_group_slug(group))
}

be_domain_group_toggle_input_id <- function(group) {
  paste0("domains_", be_domain_group_slug(group), "_all")
}

be_domain_group_choices <- function() {
  registry <- be_domain_registry()
  registry <- registry[registry$id != "participants", , drop = FALSE]
  groups <- split(registry, registry$group)
  group_order <- c(
    "Clinical",
    "Genetics / Biomarkers",
    "Surveys",
    "Neuropsych",
    "Imaging / LP",
    "Sleep / PSG / Actigraphy"
  )
  groups <- groups[intersect(group_order, names(groups))]
  lapply(groups, function(group_registry) {
    stats::setNames(group_registry$id, group_registry$label)
  })
}
