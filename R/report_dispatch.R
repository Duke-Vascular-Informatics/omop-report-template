# =============================================================================
# R/report_dispatch.R
#
# Dispatcher for this report repo. GenerateReport.R sources this file and calls
# generate_report() once it has resolved a results directory and read
# _report_config.yaml. The starter below already renders a title page and the
# standard supplement (S1 source data, S2 computable phenotypes, S3 cohort and
# variable definitions). It exists as its own file — rather than inline in
# GenerateReport.R — purely so your real report logic has an obvious place to
# land without touching the generic entry point at all.
#
# TODO [STUDY]: add your study's own tables, figures and narrative text to
# generate_report(). Use omopReportToolkit for any generic figure/table helper before writing a new
# one in R/report_helpers.R — see that package's README for what already
# exists. For a worked example of a completed dispatcher, read
# pad-amp-nhd-prog-report's R/report_extended.R (Duke-Vascular-Informatics
# org) alongside this stub.
# =============================================================================

library(officer)
library(flextable)
library(ggplot2)

# Greyscale figure styling + generic report helpers. Pinned to a commit in
# renv.lock, not a branch — see that package's README before bumping it.
library(omopReportToolkit)

source("R/report_helpers.R")
source("R/phenotype_tables.R")

# officer is functional, so every helper takes and returns `doc`.
.p  <- function(doc, text, style = "Normal") officer::body_add_par(doc, text, style = style)
.h1 <- function(doc, text) .p(doc, text, "heading 1")
.h2 <- function(doc, text) .p(doc, text, "heading 2")

#' Render the manuscript Word report from extracted result artifacts.
#'
#' @param output_dir Directory to write the rendered .docx into.
#' @param model_dirs Named character vector of per-model result directories,
#'   one per `SCORE_SUBDIRS` entry set in `GenerateReport.R` (e.g.
#'   `c(my_score = "<results_dir>/my_score")`). Empty (`character(0)`) if the
#'   study has no per-model split.
#' @param report_inputs_dir Path to `report_inputs/` (aggregate CSVs +
#'   `_report_config.yaml`), or NULL in MOCK mode.
#' @param config Named list returned by `config.R`'s `get_report_config()`
#'   (`mock_report_config()` in MOCK mode).
#' @param source_info list(label, synthetic, mock), printed on the title page so a
#'   synthetic or MOCK render cannot be mistaken for a real result.
#' @return Path to the rendered `.docx` file.
generate_report <- function(output_dir, model_dirs, report_inputs_dir, config, source_info) {
  study <- sub("-report$", "", basename(getwd()))
  mode  <- if (isTRUE(source_info$mock)) "MOCK: no results" else if (isTRUE(source_info$synthetic)) "SYNTHETIC DATA: not a real result" else ""
  # A missing file returns NULL, and the table that needs it prints "xx".
  rd    <- function(name) read_input(report_inputs_dir, name)

  doc <- officer::read_docx()

  # ---- Title page ------------------------------------------------------------
  # TODO [STUDY]: title, authors and affiliations.
  doc <- .h1(doc, study)
  if (nzchar(mode)) doc <- .p(doc, mode)
  doc <- .p(doc, paste("Rendered:", format(Sys.Date(), "%B %d, %Y")))
  doc <- .p(doc, paste("Data source:", source_info$label))

  # ---- Main text ---------------------------------------------------------------
  # TODO [STUDY]: narrative, tables and figures. Point the Methods at the standard
  #   supplement instead of listing codes in the text, for example:
  doc <- .h1(doc, "Methods")
  doc <- .p(doc, paste(
    "Supplementary Table S1 describes the source data. Supplementary Table S2 lists every computable phenotype with its",
    "clinical definition, codes and ATLAS entry, and compares each with published phenotypes in the OHDSI Phenotype Library",
    "and the VA CIPHER library. Supplementary Table S3 defines the cohort, its index date, and every outcome and covariate."))
  doc <- officer::body_add_break(doc)

  # ---- Supplement ----------------------------------------------------------------
  doc <- add_standard_supplement(doc, rd("agg_cdm_source.csv"), config)
  # TODO [STUDY]: the study's own supplementary tables, from S4.

  # ---- Write -----------------------------------------------------------------------
  out <- next_report_path(output_dir, paste0(study, if (isTRUE(source_info$mock)) "_mock" else if (isTRUE(source_info$synthetic)) "_synthetic", "_report"))
  print(doc, target = out)
  .strip_heading_autonumbering(out)   # toolkit: officer's template would print "3.2. Supplementary Table S2"
  archive_old_reports(output_dir)
  out
}
