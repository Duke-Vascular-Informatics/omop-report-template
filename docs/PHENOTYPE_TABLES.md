# The standard supplement: source data, phenotypes, definitions

Every report carries the same first three supplementary tables. The study's own
tables start at S4.

| Table | Answers | Built by | Filled from |
|---|---|---|---|
| **S1. Source data** | Which database, which release, which dates? | `build_data_source_table()` | results: `agg_cdm_source.csv`, `_report_config.yaml` |
| **S2. Computable phenotypes** | What is each phenotype, which codes count, and how does it compare with earlier work? | `build_phenotype_table()` | `inst/` (below) |
| **S3. Cohort and variable definitions** | How does the study use them: index date, criteria, windows, outcomes, covariates? | `build_variable_table()` | `inst/variable_definitions.csv` |

S2 and S3 are study design, not results, so they render before the analysis runs.
The Methods text points to them instead of listing codes.

## What one S2 row shows

| Left column | Right column |
|---|---|
| **Name** | **Clinical definition** in full: what the condition, procedure or drug class is, and what it excludes. |
| **Use:** its role in this study | Wording that differs from a published definition is bold, followed by the source it differs from, for example `[OHDSI, CIPHER]`. |
| **ATLAS:** linked concept set and cohort IDs, and whether they match what ran. **Catalog:** verified or pending | "Excludes" prints in capitals. |
| **OHDSI**, **CIPHER**, and any related phenotype of our own: linked entry, our decision, and one or two sentences on how it compares | † marks a definition the study lead has not approved. |
| **Codes** and **Excluded codes**, by code system | |

Rows are grouped by role, in this order where they apply: Cohort entry, Inclusion,
Exclusion, Exposure, Outcome, Covariates.

## Files in `inst/`

| File | Written by | One row per |
|---|---|---|
| `phenotype_spec.csv` | hand | phenotype |
| `phenotype_comparisons.csv` | hand | phenotype and source |
| `definition_highlights.csv` | hand (optional) | highlighted phrase |
| `variable_definitions.csv` | hand | variable |
| `phenotype_inventory.csv` | `extras/build_phenotype_inventory.R` | phenotype |
| `phenotype_source_codes.csv`, `phenotype_exclusion_codes.csv` | copied from the analysis repo by the same script | code set and system |

**`phenotype_spec.csv`**

| Column | Content |
|---|---|
| `section`, `phenotype`, `use` | Group heading, printed name, role in the study |
| `catalog_ids` | `phenotype_library/catalog.yaml` ids, separated by `;`. The first one's definition is printed |
| `study_definition`, `definition_approved` | Only when the study needs its own wording. Without an approval date it prints with † |
| `set_keys` | Code sets, separated by `;`, as `<cohort_id>:<concept set id>`. `key=Label` prints a label before that set |
| `codes_note` | Replaces the code list, for a phenotype not defined by codes or a cohort that enters on explicit source codes |
| `exclusion_note` | Replaces the excluded-code list |
| `atlas_note` | How the ATLAS entry differs from what ran. Required when the catalog says `diverges_from_dvi` |

**`phenotype_comparisons.csv`**

| Column | Content |
|---|---|
| `phenotype` | As in the spec |
| `source` | `OHDSI`, `CIPHER`, or a name such as `Our library` |
| `entry_ref` | OHDSI ids separated by `;`, the CIPHER query string (`uqid=...`), or a URL |
| `entry_name` | Leave empty when the search found nothing; the row prints "no matching entry" |
| `comparison` | Start with the relation (Same, Broader, Narrower, Matched by name only), then say what differs |
| `source_version`, `checked` | Library version and the date compared (`YYYY-MM-DD`); printed under the table |

Every phenotype needs an OHDSI row and a CIPHER row, including when nothing matched:
a recorded empty search differs from a search nobody ran. Change
`REQUIRED_SOURCES` in `R/phenotype_tables.R` to require other libraries.

**`definition_highlights.csv`**: `phenotype`, `phrase` (exact text from the
definition), `differs_from` (sources separated by `;`, each with a comparison line).

**`variable_definitions.csv`**: `section`, `variable`, `definition`, `source`. In
`source`, write `{Phenotype name}` to print that phenotype's ATLAS links from S2, so
the two tables cannot disagree. Keep the starter rows for index date, study period,
prior observation, criteria and follow-up: they are the cohort definition.

## Steps

1. In the analysis repo, run `Rscript scripts/build_code_lists.R` (its
   `docs/PHENOTYPE_DOCUMENTATION.md` covers the catalog fields).
2. Fill `phenotype_spec.csv`, `phenotype_comparisons.csv` and `variable_definitions.csv`.
3. Run `Rscript extras/build_phenotype_inventory.R` and commit the output.
4. Run `Rscript extras/build_phenotype_review.R` and send the Word file to the
   study lead. Record approvals in the catalog, or in `definition_approved`.
5. Repeat 1 to 4 whenever a definition, concept set or vocabulary version changes.

The build stops, instead of printing an incomplete table, when a catalog entry was
never checked against the OHDSI library, a required comparison is missing, a linked
library entry is not described, a code set has no codes, or a highlighted phrase is
no longer in its definition.
