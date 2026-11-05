be_export_domain_target_name <- function(domain) {
  paste0(
    "export_domain_",
    gsub("[^A-Za-z0-9]+", "_", domain)
  )
}

be_export_context_target_names <- function() {
  c(
    participant_redcap_df = "export_participant_redcap",
    domain_redcap_df = "export_domain_redcap",
    event_rows = "export_event_rows",
    baseline_rows = "export_baseline_redcap_rows",
    nonrepeating_event_rows = "export_nonrepeating_event_rows",
    baseline_demographics = "export_baseline_demographics",
    scaffold = "export_scaffold"
  )
}

be_export_intermediate_target_names <- function() {
  c(
    participant_scaffold = "export_participant_scaffold",
    participants_base = "export_participants_base",
    participant_year_rows = "export_participant_year_rows",
    demographics = "export_demographics",
    ses_lookup = "export_ses_lookup",
    ses = "export_ses",
    aria_lookup = "export_aria_lookup",
    mri_lookup = "export_mri_lookup",
    biomarkers_wide = "export_biomarkers_wide",
    genomics_participant = "export_genomics_participant",
    psg_lookup = "export_psg_lookup",
    psg_external_base = "export_psg_external_base",
    psg_powerspec_wide = "export_psg_powerspec_wide"
  )
}

be_export_domain_target_requirements <- function(domain) {
  entry <- be_domain_catalog()[[domain]]
  if (is.null(entry)) {
    stop("Unknown domain: ", domain, call. = FALSE)
  }
  fields <- unique(c(unlist(entry$arguments, use.names = FALSE), entry$result))
  list(
    context = intersect(fields, names(be_export_context_target_names())),
    intermediates = intersect(
      fields,
      names(be_export_intermediate_target_names())
    )
  )
}

be_export_dependency_list_expr <- function(required_fields, target_names) {
  required_fields <- unique(required_fields)
  if (!length(required_fields)) {
    return(quote(list()))
  }

  args <- lapply(required_fields, function(field) {
    as.name(target_names[[field]])
  })
  names(args) <- required_fields
  as.call(c(quote(list), args))
}

be_export_domain_target <- function(domain) {
  target_name <- be_export_domain_target_name(domain)
  requirements <- be_export_domain_target_requirements(domain)
  export_context_expr <- be_export_dependency_list_expr(
    required_fields = requirements$context,
    target_names = be_export_context_target_names()
  )
  export_intermediates_expr <- be_export_dependency_list_expr(
    required_fields = requirements$intermediates,
    target_names = be_export_intermediate_target_names()
  )

  targets::tar_target_raw(
    target_name,
    substitute(
      be_build_export_domain_output(
        domain = domain_name,
        shared_root = export_shared_root,
        years = export_cohort_years,
        cat_labels = label_option,
        export_context = export_context_value,
        export_intermediates = export_intermediates_value
      ),
      list(
        domain_name = domain,
        label_option = if (be_domain_catalog()[[domain]]$uses_labels) {
          quote(export_cat_labels)
        } else {
          "numbered"
        },
        export_context_value = export_context_expr,
        export_intermediates_value = export_intermediates_expr
      )
    )
  )
}

be_export_domain_output_target <- function(name, domains, level) {
  catalog <- be_domain_catalog()
  domains <- domains[vapply(
    domains,
    function(id) identical(catalog[[id]]$level, level),
    logical(1)
  )]
  selected_names <- vapply(
    domains,
    be_export_domain_target_name,
    character(1)
  )

  if (!length(selected_names)) {
    selected_names <- character()
  }

  build_output_expr <- as.call(c(
    quote(list),
    lapply(selected_names, as.name)
  ))

  targets::tar_target_raw(
    name,
    substitute(
      Filter(
        function(domain_output) identical(domain_output$level, domain_level),
        domain_outputs
      ),
      list(
        domain_outputs = build_output_expr,
        domain_level = level
      )
    )
  )
}

be_export_pipeline_target_names <- function(spec) {
  domains <- unique(spec$domains %||% character())
  supported_domains <- be_supported_export_domains()
  unsupported_domains <- setdiff(domains, supported_domains)

  if (length(unsupported_domains)) {
    stop(
      sprintf(
        "The following domains are not implemented yet: %s",
        paste(unsupported_domains, collapse = ", ")
      ),
      call. = FALSE
    )
  }

  unique(c(
    vapply(domains, be_export_domain_target_name, character(1)),
    "participant_domain_outputs",
    "event_domain_outputs",
    "export_data",
    "export_manifest"
  ))
}

be_target_graph <- function(
  spec = NULL,
  shared_root = NULL,
  refresh_mode = "auto"
) {
  if (is.null(spec) || is.null(shared_root)) {
    return(list(
      targets::tar_target(
        config_release_id,
        "dev"
      ),
      targets::tar_target(
        source_mode,
        "snapshot"
      )
    ))
  }

  domains <- unique(spec$domains %||% character())
  supported_domains <- be_supported_export_domains()
  unsupported_domains <- setdiff(domains, supported_domains)

  if (length(unsupported_domains)) {
    stop(
      sprintf(
        "The following domains are not implemented yet: %s",
        paste(unsupported_domains, collapse = ", ")
      ),
      call. = FALSE
    )
  }

  domain_targets <- lapply(supported_domains, be_export_domain_target)

  shared_targets <- list(
    targets::tar_target(
      export_source,
      be_export_manifest_source(spec$source),
      cue = targets::tar_cue(mode = "always"),
      deployment = "main"
    ),
    targets::tar_target(
      export_shared_root,
      shared_root,
      cue = targets::tar_cue(mode = "always"),
      deployment = "main"
    ),
    targets::tar_target(
      export_refresh_mode,
      refresh_mode,
      cue = targets::tar_cue(mode = "always"),
      deployment = "main"
    ),
    targets::tar_target(
      export_cohort_years,
      spec$cohort$years %||% NULL,
      cue = targets::tar_cue(mode = "always"),
      deployment = "main"
    ),
    targets::tar_target(
      export_participant_ids_input,
      spec$cohort$participant_ids %||% NULL,
      cue = targets::tar_cue(mode = "always"),
      deployment = "main"
    ),
    targets::tar_target(
      export_subset_file,
      spec$cohort$subset_file %||% NULL,
      cue = targets::tar_cue(mode = "always"),
      deployment = "main"
    ),
    targets::tar_target(
      export_cat_labels,
      spec$options$cat_labels %||% "named",
      cue = targets::tar_cue(mode = "always"),
      deployment = "main"
    ),
    targets::tar_target(
      export_domains,
      unique(spec$domains %||% character()),
      cue = targets::tar_cue(mode = "always"),
      deployment = "main"
    ),
    targets::tar_target(
      export_output,
      list(
        format = spec$output$format %||% "csv",
        path = spec$output$path %||% NULL
      ),
      cue = targets::tar_cue(mode = "always"),
      deployment = "main"
    ),
    targets::tar_target(
      export_participant_ids,
      {
        input_subset
        be_resolve_cohort_ids_from_inputs(
          participant_ids = export_participant_ids_input,
          subset_file = export_subset_file
        )
      }
    ),
    targets::tar_target(
      export_exclusions,
      {
        input_exclusions
        be_read_exclusions(export_shared_root)
      }
    ),
    targets::tar_target(
      export_redcap_rules,
      Filter(function(rule) rule$source == "redcap", export_exclusions)
    ),
    targets::tar_target(
      export_biomarker_rules,
      Filter(function(rule) rule$source == "biomarkers", export_exclusions)
    ),
    targets::tar_target(
      export_source_redcap,
      {
        input_redcap_raw
        be_read_snapshot_csv(export_shared_root, "redcap")
      }
    ),
    targets::tar_target(
      export_source_labels,
      if (identical(export_cat_labels, "named")) {
        if (is.null(input_redcap_labels$md5)) {
          export_source_redcap
        } else {
          be_read_snapshot_csv(export_shared_root, "redcap", "labels.csv")
        }
      } else {
        NULL
      }
    ),
    targets::tar_target(
      export_redcap_policy,
      be_mask_source(export_source_redcap, "redcap", export_redcap_rules)
    ),
    targets::tar_target(
      export_raw_redcap,
      as.data.frame(export_redcap_policy$data)
    ),
    targets::tar_target(
      export_labels_redcap,
      if (!is.null(export_source_labels)) {
        as.data.frame(
          be_mask_source(
            export_source_labels,
            "redcap",
            export_redcap_rules
          )$data
        )
      } else {
        NULL
      }
    ),
    targets::tar_target(
      export_prepared_redcap,
      be_prepare_redcap_snapshot(export_raw_redcap)
    ),
    targets::tar_target(
      export_prepared_labels_redcap,
      if (!is.null(export_labels_redcap)) {
        be_prepare_redcap_snapshot(export_labels_redcap)
      } else {
        NULL
      }
    ),
    targets::tar_target(
      export_snapshot_index,
      {
        input_snapshot_index
        be_read_snapshot_index_safe(export_shared_root)
      }
    ),
    targets::tar_target(
      export_snapshot_metadata_redcap,
      {
        input_redcap_metadata
        be_read_snapshot_metadata_safe(export_shared_root, "redcap")
      }
    ),
    targets::tar_target(
      export_snapshot_metadata_psg,
      {
        input_psg_metadata
        be_read_snapshot_metadata_safe(export_shared_root, "psg")
      }
    ),
    targets::tar_target(
      export_snapshot_metadata_biomarkers,
      {
        input_biomarkers_metadata
        be_read_snapshot_metadata_safe(export_shared_root, "biomarkers")
      }
    ),
    targets::tar_target(
      export_participant_redcap,
      be_build_export_participant_redcap(
        prepared_redcap_df = export_prepared_redcap,
        participant_ids = export_participant_ids
      )
    ),
    targets::tar_target(
      export_participant_labels_redcap,
      if (!is.null(export_prepared_labels_redcap)) {
        be_build_export_participant_redcap(
          prepared_redcap_df = export_prepared_labels_redcap,
          participant_ids = export_participant_ids
        )
      } else {
        NULL
      }
    ),
    targets::tar_target(
      export_domain_redcap,
      be_filter_years(export_participant_redcap, export_cohort_years)
    ),
    targets::tar_target(
      export_event_rows,
      be_export_reduced_rows(export_domain_redcap, be_event_key_columns())
    ),
    targets::tar_target(
      export_nonrepeating_event_rows,
      be_export_reduced_rows(
        be_nonrepeating_redcap_rows(export_domain_redcap),
        be_event_key_columns()
      )
    ),
    targets::tar_target(
      export_domain_labels_redcap,
      if (!is.null(export_participant_labels_redcap)) {
        be_filter_years(export_participant_labels_redcap, export_cohort_years)
      } else {
        NULL
      }
    ),
    targets::tar_target(
      export_baseline_demographics,
      be_baseline_demographics(export_prepared_redcap)
    ),
    targets::tar_target(
      export_baseline_labels_demographics,
      if (!is.null(export_prepared_labels_redcap)) {
        be_baseline_demographics(export_prepared_labels_redcap)
      } else {
        NULL
      }
    ),
    targets::tar_target(
      export_baseline_redcap_rows,
      be_export_reduced_rows(
        be_filter_years(export_domain_redcap, "baseline"),
        "participant_id"
      )
    ),
    targets::tar_target(
      export_baseline_source_redcap,
      be_filter_years(export_participant_redcap, "baseline")
    ),
    targets::tar_target(
      export_baseline_source_labels_redcap,
      if (!is.null(export_participant_labels_redcap)) {
        be_filter_years(export_participant_labels_redcap, "baseline")
      } else {
        NULL
      }
    ),
    targets::tar_target(
      export_scaffold,
      be_build_core_scaffold_from_event_rows(export_event_rows)
    )
  )

  shared_targets <- c(
    shared_targets,
    list(
      targets::tar_target(
        export_participant_scaffold,
        export_scaffold
      ),
      targets::tar_target(
        export_participants_base,
        be_build_participants_base(
          redcap_df = export_participant_redcap,
          years = export_cohort_years,
          baseline_demographics = export_baseline_demographics,
          scaffold = export_participant_scaffold
        )
      ),
      targets::tar_target(
        export_participant_year_rows,
        be_export_reduced_rows(
          export_domain_redcap,
          c("participant_id", "year")
        )
      ),
      targets::tar_target(
        export_demographics,
        be_build_demographics_domain(
          redcap_df = export_baseline_redcap_rows,
          years = export_cohort_years
        )
      ),
      targets::tar_target(
        export_ses_lookup,
        {
          input_ses
          be_read_ses_lookup(export_shared_root)
        }
      ),
      targets::tar_target(
        export_ses,
        be_build_ses_domain(
          redcap_df = export_domain_redcap,
          shared_root = export_shared_root,
          years = export_cohort_years,
          demographics = export_demographics,
          ses_lookup = export_ses_lookup
        )
      ),
      targets::tar_target(
        export_aria_lookup,
        {
          input_aria
          be_read_aria_lookup(export_shared_root)
        }
      ),
      targets::tar_target(
        export_mri_lookup,
        {
          input_mri
          be_read_mri_lookup(export_shared_root)
        }
      ),
      targets::tar_target(export_source_biomarkers, {
        input_biomarkers_raw
        be_read_snapshot_csv(export_shared_root, "biomarkers")
      }),
      targets::tar_target(
        export_biomarker_policy,
        be_mask_source(
          export_source_biomarkers,
          "biomarkers",
          export_biomarker_rules
        )
      ),
      targets::tar_target(
        export_raw_biomarkers,
        as.data.frame(export_biomarker_policy$data)
      ),
      targets::tar_target(
        export_biomarkers_wide,
        be_build_biomarkers_participant_wide(export_raw_biomarkers)
      ),
      targets::tar_target(
        export_genomics_participant,
        be_build_genomics_participant_domain(
          redcap_df = export_domain_redcap,
          years = export_cohort_years
        )
      ),
      targets::tar_target(
        export_psg_lookup,
        {
          input_psg_raw
          be_read_psg_lookup(export_shared_root)
        }
      ),
      targets::tar_target(
        export_psg_external_base,
        be_build_psg_external_base(
          redcap_df = export_domain_redcap,
          shared_root = export_shared_root,
          years = export_cohort_years,
          scaffold = export_scaffold,
          psg_lookup = export_psg_lookup
        )
      ),
      targets::tar_target(
        export_psg_powerspec_wide,
        {
          input_psg_powerspec
          be_read_psg_powerspec_wide(export_shared_root)
        }
      )
    )
  )

  c(
    be_export_input_targets(spec, shared_root),
    shared_targets,
    domain_targets,
    list(
      targets::tar_target_raw(
        "export_exclusion_audit",
        if ("biomarkers" %in% domains) {
          quote(c(export_redcap_policy$audit, export_biomarker_policy$audit))
        } else {
          quote(export_redcap_policy$audit)
        }
      ),
      be_export_domain_output_target(
        name = "participant_domain_outputs",
        domains = domains,
        level = "participant"
      ),
      be_export_domain_output_target(
        name = "event_domain_outputs",
        domains = domains,
        level = "event"
      ),
      targets::tar_target(
        export_data,
        be_apply_export_label_mode(
          output = be_finalize_export_output(
            output = be_reduce_export_domain_outputs(
              c(event_domain_outputs, participant_domain_outputs)
            ),
            scaffold = export_scaffold
          ),
          cat_labels = export_cat_labels,
          export_context = list(
            domain_redcap_df = export_domain_redcap,
            domain_labels_redcap_df = export_domain_labels_redcap,
            baseline_demographics = export_baseline_demographics,
            baseline_labels_demographics = export_baseline_labels_demographics,
            baseline_redcap_rows = export_baseline_source_redcap,
            baseline_labels_redcap_rows = export_baseline_source_labels_redcap
          ),
          source_fields = be_export_output_source_fields(
            c(event_domain_outputs, participant_domain_outputs)
          ),
          source_levels = be_export_output_source_levels(
            c(event_domain_outputs, participant_domain_outputs)
          )
        )
      ),
      targets::tar_target(
        snapshot_metadata,
        be_build_snapshot_metadata(
          snapshot_index = export_snapshot_index,
          redcap_metadata = export_snapshot_metadata_redcap,
          psg_metadata = export_snapshot_metadata_psg,
          biomarkers_metadata = export_snapshot_metadata_biomarkers
        )
      ),
      targets::tar_target(
        export_manifest,
        be_build_export_manifest(
          spec = list(
            shared = list(root = export_shared_root),
            source = export_source,
            cohort = list(
              years = export_cohort_years,
              subset_file = export_subset_file,
              participant_ids = export_participant_ids_input
            ),
            domains = export_domains,
            options = list(cat_labels = export_cat_labels),
            output = export_output
          ),
          shared_root = export_shared_root,
          refresh_mode = export_refresh_mode,
          snapshot_metadata = snapshot_metadata,
          execution_mode = "targets",
          exclusions_applied = export_exclusion_audit,
          input_versions = export_input_versions
        )
      )
    )
  )
}
