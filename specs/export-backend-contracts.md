# Export backend contracts

This describes the implementation, not a second product specification or work tracker.
Product references remain [the system specification](system-spec.md),
[the implementation plan](implementation-plan.md), and
[the exclusions contract](exclusions.md).

## Boundaries and flow

1. [`app_server.R`](../R/app_server.R) captures an immutable export request and
   starts a bounded job through [`export_jobs.R`](../R/export_jobs.R). The Shiny
   process polls messages/results; it does not execute the export synchronously.
2. [`export_run.R`](../R/export_run.R) validates the request, records its log,
   invokes the pipeline, and publishes the CSV/manifest.
3. [`export_pipeline.R`](../R/export_pipeline.R) owns the local targets-store
   lock, execution budget, generated graph script, and post-run input checks.
4. [`targets_graph.R`](../R/targets_graph.R) composes source reads, exclusion
   policy, preparation, scoped reductions, domain builders, presentation, and audit
   metadata. Unselected source snapshots remain lazy.
5. [`publication.R`](../R/publication.R) stages complete outputs and protects
   replacements with locks, rollback, and retained recovery copies.

Researchers still launch the app, select options, and write CSV output. Neither
worker execution nor source reading needs REDCap credentials.

## Adding a domain

[`domain_catalog.R`](../R/domain_catalog.R) owns IDs, UI labels/groups, builder
arguments, required external sources, output grain, eligible row scope, label-option
dependence, and duplicate-output-key policy. UI choices, validation, and target
requirements derive from that catalogue. Add calculations and source-field maps in
the appropriate `R/domain_*.R` module, not a second domain switch elsewhere.

Output grain and input eligibility are separate. An olfactory output is event-grain,
but its source rows must be non-repeating **before** reduction. Baseline and
participant-year reductions are different views, not interchangeable event tables.
A builder declares categorical source fields/levels; derived numerical scores are
not relabelled as though they were raw categorical values.

`test-domain-catalog.R` checks descriptor coverage and builder argument names.
Existing domain exports are regression-tested in `test-export-run.R`.

## Table ownership and identity

The shared implementations in [`table_contracts.R`](../R/table_contracts.R),
[`table_pivots.R`](../R/table_pivots.R), and
[`assemble_export.R`](../R/assemble_export.R) use `data.table` for parsing,
grouping, compound-key matching, row expansion, binding, and pivots. Lists and
vectors remain appropriate for configuration, field maps, and scalar calculations.

Existing domain interfaces still accept/return data frames as compatibility
boundaries. Do not pass a shared target or cached snapshot into a by-reference
`set*`/`:=` operation: mutating implementations first own a `copy()`. Tests cover
masking and pivot input immutability. CSV parsing preserves textual identifiers
and postcodes. A narrow reference-parser fallback handles quoted payloads because
`fread()` retains doubled CSV quotes in the supported environment.

| View | Keys | Reduction/selection |
| --- | --- | --- |
| Event | `participant_id`, `event_name`, `year` | First nonempty value per field |
| Baseline | `participant_id` | Baseline eligibility, then first nonempty |
| Participant-year | `participant_id`, `year` | First nonempty across eligible events |
| Non-repeating event | Event keys | Remove repeating rows before reduction |
| Repeat slots | Event keys plus normalized instance | Explicit legacy last-record policy, including missing values |

Missing key values are distinct from the literal string `<NA>`; joins do not encode
compound keys into delimiter-separated strings. Shared reductions preserve typed
missing values and established key ordering. Joins preserve the left-side row order;
pivots specify column order explicitly and refuse implicit count aggregation.
Existing omission of all-empty output columns is preserved.

The production graph materializes reduced views as named targets. A scalar
prepared/unique-key marker describes the table carrying it; another whole table is
not hidden in its attributes. Direct assembly/reader helpers retain compatibility
adapters, but there is only one production execution mode: `targets`.

## Labels, exclusions, and freshness

Label presentation matches original raw and labelled record identities independently,
including available event/repeat identity fields. It selects the contributing raw
record **per field**, not the raw row's position in the labels file. Baseline labels
use original baseline records even in follow-up-only exports; reduced rows are not
valid record identities. Education labels mirror the existing raw-source fallback
priority. Numeric measurements are not replaced with numbers from a label snapshot.

[`exclusions.R`](../R/exclusions.R) returns explicit `data` and `audit` values for
the graph. Reading a source and masking it are separate targets, so changed rules
reuse unchanged source reads. Raw and labelled views are masked before cohort
selection, reductions, calculations, or presentation. Rules do not delete rows,
unused sources remain lazy, and audit counts retain rule order and loaded-source
scope. Participant-specific rules/reasons are not copied into manifests.

[`input_inventory.R`](../R/input_inventory.R) fingerprints paths and contents,
including missing optional files. Replacement, creation, and deletion therefore
invalidate the appropriate consumers even at unchanged paths. Manifests record the
selected `input_versions`; a completed graph is rejected if those inputs changed
while it ran. These fingerprints also cover metadata, lookup files, subset files,
and exclusions. Pending app/snapshot publications are rejected before and after
execution.

## Execution budgets and process lifetime

The default is one worker. `BACH_EXPORTER_PARALLEL_WORKERS`, the corresponding R
option, and the existing `parallel_workers` argument can explicitly request crew
workers. Each worker uses one `data.table` thread, and the caller's thread settings
are restored afterward. Cheap fingerprint/settings targets run in the targets main
process—inside the background job, not inside Shiny—to avoid worker round trips.

Jobs have a 20-minute default deadline (`bachExporter.export_timeout_seconds`),
stream complete JSON-line messages, retain terminal results, and are cancelled when
their Shiny session closes. Duplicate clicks do not create a second job. Store,
publication, and history locks protect separate processes; per-session busy state
alone is not a filesystem lock. Injected synchronous runners remain a test/custom
runner compatibility seam, not the production default.

## Publication and launch consistency

Snapshot refresh stages schema, REDCap, PSG, and index updates before publishing any
of them. Unrefreshed families are not overwritten. Record-family replacement keeps
raw/label/metadata contents together and removes obsolete labels. App publication
validates its staged bundle, refuses different code under an existing build ID, and
retains previous app/launcher/side-data copies until validation succeeds.

Multiple-file replacement is **not** a cross-file atomic transaction. Ordinary
errors roll back previous files. A killed process can leave a
`.bach-backup-<destination>` directory containing numbered prior copies and
`recovery.json`. Do not delete it merely to bypass the retry protection. Preserve it,
inspect the journal as administrator, restore a complete previous generation or
complete a validated replacement, and remove it only after verification. Readers
refuse pending app/snapshot publications. CSV sidecars contain `output_md5` so a
CSV/manifest pair can be checked explicitly.

The launcher copies and verifies a local source bundle before dependency restoration
and package installation. Installed execution uses its package namespace rather than
silently loading a nearby checkout. Active apps reject changed build identities;
a different already-loaded package build requires restarting R.

These safeguards depend on the destination filesystem's rename and lock semantics.
Validate them on the deployed share and supported Windows/macOS R environments;
local synthetic tests do not establish distributed-filesystem guarantees.

## Verification and measurement

From the development environment:

```sh
Rscript --vanilla scripts/check-dev-env.R
Rscript --vanilla tests/testthat.R
Rscript --vanilla scripts/check-installed-package.R
Rscript --vanilla scripts/check-installed-package.R --benchmark
```

The installed check builds only the release whitelist, uses synthetic snapshots and
isolated temporary libraries/configuration/caches, and runs package-only serial,
crew, and supervised background processes with startup profiles disabled. It
verifies cold/warm-cache, background-job, and worker-count output equivalence;
warnings fail the check rather than silently accepting a crew-to-serial fallback.
The benchmark compares 1/2/4 workers on a 300-person wide fixture and reports timing,
serialized target sizes, and main-process R heap usage. That heap figure is **not**
aggregate worker RSS, and synthetic results are not production speedup claims.

Provenance: the source modules linked above, the focused contract tests under
`tests/testthat/`, and the installed-package check are the evidence for this view.
