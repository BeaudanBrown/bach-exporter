# One descriptor per domain owns selection, dependencies and row semantics.
# Calculations/field maps stay in their domain modules; this is not a scoring DSL.
be_domain_catalog <- function() {
  event <- function(
    label,
    group,
    ...,
    scope = "event",
    level = "event",
    builder = NULL,
    result = NULL,
    sources = character(),
    labels = FALSE,
    duplicates = FALSE
  ) {
    list(
      label = label,
      group = group,
      level = level,
      row_scope = scope,
      arguments = c(
        list(redcap_df = "domain_redcap_df", years = "years"),
        list(...)
      ),
      builder = builder,
      result = result,
      sources = sources,
      uses_labels = labels,
      allow_duplicate_keys = duplicates
    )
  }
  catalog <- list(
    participants = event(
      "Participants",
      "Required",
      baseline_demographics = "baseline_demographics",
      participants_base = "participants_base"
    ),
    participant_screening = event(
      "Participant Screening",
      "Surveys",
      baseline_demographics = "baseline_demographics",
      scope = "baseline",
      level = "participant"
    ),
    mri_screening = event("MRI Screening", "Imaging / LP", scope = "baseline"),
    mri = event(
      "MRI",
      "Imaging / LP",
      shared_root = "shared_root",
      mri_lookup = "mri_lookup",
      scope = "baseline",
      sources = "mri"
    ),
    lp_screening = event("LP Screening", "Imaging / LP", scope = "baseline"),
    lp = event("Lumbar Puncture", "Imaging / LP"),
    moca = event(
      "MoCA",
      "Neuropsych",
      participant_year_rows = "participant_year_rows",
      scope = "participant_year"
    ),
    ad8 = event(
      "AD8",
      "Neuropsych",
      participant_year_rows = "participant_year_rows",
      scope = "participant_year"
    ),
    ucla = event(
      "UCLA Loneliness",
      "Neuropsych",
      participant_year_rows = "participant_year_rows",
      scope = "participant_year"
    ),
    demographics = event(
      "Demographics",
      "Surveys",
      scope = "baseline",
      result = "demographics"
    ),
    cesd = event("CES-D", "Surveys", scope = "baseline"),
    stai = event("STAI", "Surveys", scope = "baseline"),
    pss = event("PSS", "Surveys", scope = "baseline"),
    cdrisc = event("CD-RISC", "Surveys", scope = "baseline"),
    das = event("DAS", "Surveys"),
    informant_das = event("Informant DAS", "Surveys"),
    mfi = event("MFI", "Surveys"),
    ses = event(
      "SES",
      "Surveys",
      shared_root = "shared_root",
      demographics = "demographics",
      ses_lookup = "ses_lookup",
      scope = "baseline",
      result = "ses",
      sources = "ses"
    ),
    aria = event(
      "ARIA",
      "Surveys",
      shared_root = "shared_root",
      ses = "ses",
      aria_lookup = "aria_lookup",
      scope = "baseline",
      sources = c("ses", "aria")
    ),
    ipaq = event("IPAQ", "Surveys", scope = "baseline"),
    rhhi = event("RHHI", "Surveys", scope = "baseline"),
    minddiet = event("MIND Diet", "Surveys", scope = "baseline"),
    alcohol = event("Alcohol Questionnaire", "Surveys", scope = "baseline"),
    cfi = event("CFI", "Surveys", scope = "baseline"),
    global_health = event("Global Health", "Surveys", scope = "baseline"),
    biomarkers = event(
      "Biomarkers",
      "Genetics / Biomarkers",
      shared_root = "shared_root",
      scaffold = "scaffold",
      biomarker_wide = "biomarkers_wide",
      sources = "biomarkers_raw"
    ),
    genomics = event(
      "Genomics",
      "Genetics / Biomarkers",
      scaffold = "scaffold",
      genomics_participant = "genomics_participant"
    ),
    bloods = event("Bloods / Pathology", "Clinical", scope = "baseline"),
    vitals = event("Vitals", "Clinical", scope = "baseline"),
    bp24h = event("24h Blood Pressure", "Clinical", scope = "baseline"),
    medical_history = event("Medical History", "Clinical", duplicates = TRUE),
    cdr = event("CDR", "Neuropsych"),
    mmse = event("MMSE", "Neuropsych"),
    sydbat = event("SYDBAT", "Neuropsych"),
    logical_memory = event("Logical Memory", "Neuropsych"),
    visual_reproduction = event("Visual Reproduction", "Neuropsych"),
    tmt = event("Trail Making Test", "Neuropsych"),
    fab = event("Frontal Assessment Battery", "Neuropsych"),
    cowat = event("COWAT", "Neuropsych"),
    hvot = event("HVOT", "Neuropsych"),
    tasit = event("TASIT", "Neuropsych"),
    topf = event("TOPF", "Neuropsych"),
    dementia_status = event("Dementia Status", "Neuropsych"),
    olfactory = event("Olfactory", "Neuropsych", scope = "nonrepeating_event"),
    psqi = event("PSQI", "Sleep / PSG / Actigraphy"),
    ess = event("ESS", "Sleep / PSG / Actigraphy"),
    isi = event("ISI", "Sleep / PSG / Actigraphy"),
    psg_screening = event("PSG Screening", "Sleep / PSG / Actigraphy"),
    psg_sleephealth = event("PSG Sleep Health", "Sleep / PSG / Actigraphy"),
    psg_sleepmed = event(
      "PSG Sleep Medications",
      "Sleep / PSG / Actigraphy",
      scope = "repeating"
    ),
    psg_morningquest = event(
      "PSG Morning Questionnaire",
      "Sleep / PSG / Actigraphy"
    ),
    psg_summary = event(
      "PSG Summary",
      "Sleep / PSG / Actigraphy",
      shared_root = "shared_root",
      scaffold = "scaffold",
      psg_base = "psg_external_base",
      sources = "psg_raw"
    ),
    psg_full = event(
      "PSG Full",
      "Sleep / PSG / Actigraphy",
      shared_root = "shared_root",
      scaffold = "scaffold",
      psg_base = "psg_external_base",
      cat_labels = "cat_labels",
      sources = "psg_raw",
      labels = TRUE
    ),
    psg_powerspec = event(
      "PSG Power Spectral",
      "Sleep / PSG / Actigraphy",
      shared_root = "shared_root",
      scaffold = "scaffold",
      powerspec_wide = "psg_powerspec_wide",
      sources = "psg_powerspec"
    ),
    actigraphy_full = event("Actigraphy Full", "Sleep / PSG / Actigraphy"),
    actigraphy_summary = event(
      "Actigraphy Summary",
      "Sleep / PSG / Actigraphy"
    ),
    similarities = event(
      "Similarities",
      "Neuropsych",
      participant_year_rows = "participant_year_rows",
      scope = "participant_year"
    ),
    prose_passages = event(
      "Prose Passages",
      "Neuropsych",
      participant_year_rows = "participant_year_rows",
      scope = "participant_year"
    ),
    cognitive_screening = event(
      "Cognitive Screening",
      "Neuropsych",
      participant_year_rows = "participant_year_rows",
      scope = "participant_year"
    ),
    medications = event(
      "Medications",
      "Clinical",
      scaffold = "scaffold",
      baseline_demographics = "baseline_demographics",
      builder = "be_build_medications_wide_domain",
      scope = "repeating"
    )
  )
  for (id in names(catalog)) {
    catalog[[id]]$id <- id
    catalog[[id]]$arguments$redcap_df <- switch(
      catalog[[id]]$row_scope,
      event = "event_rows",
      baseline = "baseline_rows",
      nonrepeating_event = "nonrepeating_event_rows",
      "domain_redcap_df"
    )
    catalog[[id]]$builder <- catalog[[id]]$builder %||%
      paste0("be_build_", id, "_domain")
    catalog[[id]]$keys <- if (catalog[[id]]$level == "participant") {
      "participant_id"
    } else {
      be_event_key_columns()
    }
  }
  catalog$participants$arguments$redcap_df <- "participant_redcap_df"
  catalog$participant_screening$arguments$redcap_df <- "participant_redcap_df"
  catalog$participant_screening$arguments$years <- NULL
  catalog
}

be_supported_export_domains <- function() names(be_domain_catalog())

be_export_domain_registry <- function(
  shared_root,
  years = NULL,
  cat_labels = "named",
  export_context,
  export_intermediates
) {
  inputs <- c(
    list(shared_root = shared_root, years = years, cat_labels = cat_labels),
    export_context,
    export_intermediates
  )
  lapply(be_domain_catalog(), function(entry) {
    entry$build <- function() {
      if (!is.null(entry$result) && !is.null(inputs[[entry$result]])) {
        return(inputs[[entry$result]])
      }
      args <- lapply(entry$arguments, function(name) {
        value <- inputs[[name]]
        rows <- inputs$domain_redcap_df
        # Compatibility for direct domain assembly. The production graph passes
        # these row sets explicitly and never attaches them to another table.
        if (is.null(value) && !is.null(rows)) {
          value <- switch(
            name,
            event_rows = be_mark_reduced_rows(
              be_redcap_event_rows(rows) %||%
                be_reduce_redcap_rows(rows, be_event_key_columns()),
              be_event_key_columns()
            ),
            baseline_rows = be_mark_reduced_rows(
              be_export_baseline_rows(rows),
              "participant_id"
            ),
            nonrepeating_event_rows = be_nonrepeating_redcap_rows(rows),
            NULL
          )
        }
        value
      })
      do.call(get(entry$builder, mode = "function"), args)
    }
    entry
  })
}
