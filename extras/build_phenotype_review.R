# =============================================================================
# extras/build_phenotype_review.R
#
# Purpose : Write Supplementary Tables S2 and S3 as a short Word file that a
#           co-author can review before any results exist.
# Inputs  : the inst/ files described in docs/PHENOTYPE_TABLES.md.
# Output  : reports/<study>_phenotype_review_<date>.docx (gitignored). Definitions
#           only: no results, no patient data, no database access. Never overwrites
#           a file, which may hold comments; older versions move to reports/archive/.
# Run     : dev container, from this folder: Rscript extras/build_phenotype_review.R
# =============================================================================
source("R/report_helpers.R")
source("R/phenotype_tables.R")

study <- sub("-report$", "", basename(getwd()))
inv   <- read_phenotype_inventory()
if (is.null(inv)) stop("Nothing to review yet: run extras/build_phenotype_inventory.R first")
doc <- officer::body_set_default_section(officer::read_docx(), officer::prop_section(
  page_size    = officer::page_size(orient = "landscape", width = 8.5, height = 11),
  page_margins = officer::page_mar(top = 0.8, bottom = 0.8, left = 0.9, right = 0.9)))
add <- function(doc, x, style = "Normal") officer::body_add_par(doc, x, style = style)
doc <- add(doc, paste0(study, ": phenotype and cohort definitions for review"), "heading 1")
doc <- add(doc, "Blue text is a link: ATLAS IDs open the concept set or cohort, and OHDSI and CIPHER entries open the published phenotype we compared with ours. The Use line says how the study uses each phenotype.")
doc <- add(doc, "Computable phenotypes", "heading 2")
doc <- flextable::body_add_flextable(doc, build_phenotype_table(inv))
doc <- officer::body_add_break(doc)
doc <- add(doc, "Cohort and variable definitions", "heading 2")
doc <- flextable::body_add_flextable(doc, build_variable_table(inv))
dir.create("reports", showWarnings = FALSE)
out <- next_report_path("reports", paste0(study, "_phenotype_review"))
print(doc, target = out)
message("Wrote ", out)
archive_old_reports("reports")
