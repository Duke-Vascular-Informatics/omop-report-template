# Report-input contract

The analysis repo's `R/extract_report_inputs.R` writes these files to
`output/report_inputs/`. TODO [STUDY]: add a row for each file your study adds, and
keep this list in step with that script.

All files hold aggregate counts. A count below the minimum is written as the
**negative threshold** (`-5` prints as `<5`). `-1` marks a larger count withheld
because it would reveal a small one by subtraction (prints as `withheld`). A missing
file renders as a shell (`xx`).

| File | Columns | Used in |
|---|---|---|
| `_report_config.yaml` | `project_name`, `cdm_database_name`, `study_start_date`, `study_end_date`, `extraction_date`, `min_cell_count_applied` | Title page, Table S1 |
| `agg_cdm_source.csv` | `cdm_holder` (organization only), `source_release_date`, `cdm_release_date`, `cdm_version`, `vocabulary_version` | Table S1 |

Files in `inst/` are study design, not results: see [PHENOTYPE_TABLES.md](PHENOTYPE_TABLES.md).
