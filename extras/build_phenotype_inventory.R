# =============================================================================
# extras/build_phenotype_inventory.R
#
# Purpose : Build the static inputs to Supplementary Table S2 (computable
#           phenotypes) from the workspace phenotype catalog and the analysis repo.
# Inputs  : inst/phenotype_spec.csv               this study's phenotypes (by hand)
#           ../phenotype_library/catalog.yaml     definitions, ATLAS ids, library links
#           ../<study>/inst/phenotype_source_codes.csv, phenotype_exclusion_codes.csv
#                                                 built there by scripts/build_code_lists.R
# Outputs : inst/phenotype_inventory.csv, and copies of the two code files. Commit all.
# Notes   : DEVELOPMENT-TIME ONLY; no database access. The report never reads the
#           catalog when it renders, so this repo stays self-contained. Rerun after
#           any change to the spec, the catalog or the code lists, from this folder:
#             Rscript extras/build_phenotype_inventory.R
#           CATALOG_PATH and ANALYSIS_REPO override the default locations.
# =============================================================================
env_or <- function(name, default) { v <- Sys.getenv(name); if (nzchar(v)) v else default }
`%||%` <- function(a, b) if (is.null(a)) b else a
catalog_path  <- env_or("CATALOG_PATH", "../phenotype_library/catalog.yaml")
analysis_repo <- env_or("ANALYSIS_REPO", file.path("..", sub("-report$", "", basename(getwd()))))

spec <- utils::read.csv("inst/phenotype_spec.csv", stringsAsFactors = FALSE, na.strings = character(0), colClasses = "character")
if (!nrow(spec)) stop("inst/phenotype_spec.csv has no rows yet: add this study's phenotypes first (docs/PHENOTYPE_TABLES.md)")
if (anyDuplicated(spec$phenotype)) stop("inst/phenotype_spec.csv: duplicate phenotype ", spec$phenotype[duplicated(spec$phenotype)][1])

catalog <- yaml::read_yaml(catalog_path)
entries <- c(catalog$entries, catalog$concept_sets)
names(entries) <- vapply(entries, function(e) e$id %||% "", "")

# ---- Catalog field helpers -----------------------------------------------------

#' ATLAS references of an entry, as "1234567 concept set". An entry marked
#' matches_definition: false differs from the approved definition, so readers are not sent there.
dvi_refs <- function(e) {
  ea <- e$external_alignment
  if (is.null(ea)) return(character(0))
  if (!is.null(ea$id) || !is.null(ea$atlas_id)) ea <- list(ea)   # a single reference, not a list of them
  ea <- Filter(function(x) !identical(x$matches_definition, FALSE), ea)
  vapply(ea, function(x) trimws(paste(x$atlas_id %||% x$id %||% "",
                                      gsub("_", " ", sub("_definition$", "", x$type %||% "")))), "")
}
#' OHDSI Phenotype Library entries compared, as "371 deviates".
pl_links <- function(e) {
  l <- vapply(e$ohdsi_pl_links %||% list(), function(x) paste(x$pl_id, gsub("_", " ", x$decision %||% "compared")), "")
  if (length(l)) l else as.character(e$ohdsi_pl_id %||% character(0))
}
#' alignment_status is "tag: free text"; the table uses the tag only.
status_tag <- function(e) gsub("_", " ", sub(":.*$", "", trimws(e$alignment_status %||% "")))
squash     <- function(s) trimws(gsub("\\s+", " ", s %||% ""))
collect    <- function(es, f) unique(Filter(nzchar, unlist(lapply(es, f))))

# ---- One row per phenotype -------------------------------------------------------
rows <- lapply(seq_len(nrow(spec)), function(i) {
  s   <- spec[i, ]
  ids <- Filter(nzchar, trimws(strsplit(s$catalog_ids, ";")[[1]]))
  if (length(miss <- setdiff(ids, names(entries)))) stop("catalog id(s) not found: ", paste(miss, collapse = ", "))
  es <- entries[ids]
  unchecked <- ids[vapply(es, function(e) is.null(e$ohdsi_pl_checked), TRUE)]
  if (length(unchecked)) stop("OHDSI Phenotype Library not checked for: ", paste(unchecked, collapse = ", "), " (Rule 1, Tier 1a)")
  dvi <- collect(es, dvi_refs)
  # A composite without an ATLAS entry of its own points to its components' cohorts.
  if (!length(dvi)) dvi <- grep("cohort", collect(entries[intersect(unlist(lapply(es, `[[`, "component_ids")), names(entries))], dvi_refs), value = TRUE)
  data.frame(
    section = s$section, phenotype = s$phenotype, use = s$use,
    catalog = paste(ids, collapse = "; "),
    status  = if (length(es)) paste(collect(es, function(e) e$status %||% ""), collapse = "/") else "gap",
    dvi     = paste(dvi[order(!grepl("concept set", dvi))], collapse = "; "),
    dvi_alignment = paste(collect(es, status_tag), collapse = "; "),
    ohdsi_pl = paste(collect(es, pl_links), collapse = "; "),
    # When a row names several entries, the first one's definition is shown: list the main entry first.
    clinical_definition = c(collect(es, function(e) squash(e$clinical_definition)), "")[1],
    study_definition = s$study_definition, definition_approved = s$definition_approved,
    stringsAsFactors = FALSE)
})
inv <- do.call(rbind, rows)
utils::write.csv(inv, "inst/phenotype_inventory.csv", row.names = FALSE)

# ---- Code lists from the analysis repo ---------------------------------------------
for (f in c("phenotype_source_codes.csv", "phenotype_exclusion_codes.csv")) {
  from <- file.path(analysis_repo, "inst", f)
  if (file.exists(from)) file.copy(from, file.path("inst", f), overwrite = TRUE)
  else message("[inventory] ", from, " not found: run scripts/build_code_lists.R in the analysis repo")
}
cat(sprintf("[inventory] %d phenotypes; %d without a clinical definition; %d without an ATLAS reference; %d not yet in the catalog\n",
            nrow(inv), sum(!nzchar(inv$clinical_definition) & !nzchar(inv$study_definition)), sum(!nzchar(inv$dvi)), sum(inv$status == "gap")))
