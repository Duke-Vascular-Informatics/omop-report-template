# =============================================================================
# R/phenotype_tables.R
#
# Purpose : The three supplementary tables every report carries:
#             S1  source data            build_data_source_table()
#             S2  computable phenotypes  build_phenotype_table()
#             S3  cohort and variable definitions  build_variable_table()
#           add_standard_supplement() writes all three into the document.
# Inputs  : S1: agg_cdm_source.csv and _report_config.yaml (results).
#           S2, S3: the files in inst/ (study design, not results), so they are
#           the same in every render. Column reference: docs/PHENOTYPE_TABLES.md.
# Outputs : flextable objects.
# Assumes : R/report_helpers.R is sourced first (style_table, %||%). No database
#           access, and the phenotype catalog is never read here: it is copied at
#           development time by extras/build_phenotype_inventory.R.
#
# These tables follow the layout reviewed in the lab's most recent studies. Change
# the content in inst/, not the layout here, so that reports stay comparable.
# =============================================================================

# ============================================================================
# 1. Links and labels
# ============================================================================

# TODO [WORKSPACE]: your lab's ATLAS label and instance (see ../CLAUDE.md, Rule 1).
LAB_LABEL    <- "[DVI]"
ATLAS_NAME   <- "the public OHDSI ATLAS demo instance (atlas-demo.ohdsi.org)"
ATLAS_UI     <- "https://atlas-demo.ohdsi.org/#/"
# The library's own ATLAS needs a sign-in, so entries link to its public GitHub definition.
PL_ENTRY     <- "https://github.com/OHDSI/PhenotypeLibrary/blob/main/inst/cohorts/%s.json"
CIPHER_ENTRY <- "https://phenomics.va.ornl.gov/web/cipher/phenotype-viewer?%s"

# Published libraries every phenotype must be compared with (a "no matching entry" line counts).
REQUIRED_SOURCES <- c("OHDSI", "CIPHER")

# The catalog's Rule 1 decision, in words a reader understands.
DECISION_LABELS <- c("aligned" = "aligned", "aligned with deviation" = "aligned, with documented differences",
                     "deviates" = "related, but defined differently")

# Move the codes to a full-width row when they would run this many lines past the definition.
WIDE_GAP <- 4

.link <- function(text, url) flextable::hyperlink_text(text, url = url,
  props = officer::fp_text_lite(color = "#0563C1", underlined = TRUE))

.read_static <- function(path) {
  if (!file.exists(path)) return(NULL)
  # An unquoted comma would silently shift or cut a row.
  if (length(unique(stats::na.omit(utils::count.fields(path, ",", quote = "\"")))) > 1L)
    stop(path, ": a line has too many or too few columns (quote any text that contains a comma)")
  utils::read.csv(path, stringsAsFactors = FALSE, na.strings = character(0), colClasses = "character")
}

#' Read inst/phenotype_inventory.csv; NULL when it is absent or has no rows yet.
read_phenotype_inventory <- function(path = "inst/phenotype_inventory.csv") {
  inv <- .read_static(path)
  if (is.null(inv) || !nrow(inv)) { message("[report] ", path, " has no phenotypes yet"); return(NULL) }
  inv
}

#' Text chunks in which each "<id> cohort" or "<id> concept set" links to its ATLAS page.
atlas_link_chunks <- function(x) {
  pat  <- "[0-9]{6,} (concept set|cohort)"
  hit  <- regmatches(x, gregexpr(pat, x))[[1]]
  rest <- strsplit(paste0(x, " "), pat)[[1]]
  out  <- list(flextable::as_chunk(rest[1]))
  for (i in seq_along(hit)) {
    id  <- sub(" .*", "", hit[i])
    url <- paste0(ATLAS_UI, if (grepl("cohort", hit[i])) paste0("cohortdefinition/", id) else paste0("conceptset/", id, "/expression"))
    out <- c(out, list(.link(hit[i], url), flextable::as_chunk(rest[i + 1])))
  }
  out
}

#' Rule 1 decisions by OHDSI id, from "371 deviates; 999 aligned with deviation".
.pl_decisions <- function(x) {
  p <- strsplit(x, ";\\s*")[[1]]
  stats::setNames(sub("^[0-9]+ ?", "", p), sub(" .*$", "", p))
}

#' One line per published or related entry: "OHDSI 371 (name; decision). How it compares."
#' @param cmp Rows of inst/phenotype_comparisons.csv for one phenotype.
#' @param pl  The inventory's `ohdsi_pl` text for that phenotype.
comparison_chunks <- function(cmp, pl) {
  dec <- .pl_decisions(pl)
  unlist(lapply(seq_len(nrow(cmp)), function(i) {
    r <- cmp[i, ]
    lead <- list(flextable::as_b(paste0("\n", r$source, if (nzchar(r$entry_name)) " " else ": ")))
    if (!nzchar(r$entry_name)) return(c(lead, list(flextable::as_chunk("no matching entry."))))
    ref <- if (r$source == "OHDSI") {
      ids <- strsplit(r$entry_ref, ";\\s*")[[1]]
      how <- unique(stats::na.omit(DECISION_LABELS[dec[ids]]))
      c(unlist(lapply(seq_along(ids), function(k) c(if (k > 1) list(flextable::as_chunk(", ")),
                                                    list(.link(ids[k], sprintf(PL_ENTRY, ids[k]))))), recursive = FALSE),
        list(flextable::as_chunk(sprintf(" (%s)", paste(c(r$entry_name, how), collapse = "; ")))))
    } else if (r$source == "CIPHER" && nzchar(r$entry_ref)) list(.link(r$entry_name, sprintf(CIPHER_ENTRY, r$entry_ref)))
    else if (grepl("^https?://", r$entry_ref)) list(.link(r$entry_name, r$entry_ref))
    else list(flextable::as_chunk(sprintf("(%s)", r$entry_name)))
    c(lead, ref, list(flextable::as_chunk(paste0(". ", r$comparison))))
  }), recursive = FALSE)
}

#' Capitals for "exclude(s/d)" and "excluding", so a reader sees where the exclusions start.
caps_exclude <- function(x) gsub("\\b(exclud(e|es|ed|ing))\\b", "\\U\\1", x, ignore.case = TRUE, perl = TRUE)

# ============================================================================
# 2. Supplementary Table S1: source data
# ============================================================================

#' The database, dates and run behind the report.
#' @param cs agg_cdm_source.csv, or NULL (prints "xx"). @param config Report config.
build_data_source_table <- function(cs, config) {
  mock <- is.null(cs)
  val  <- function(col) {
    v <- if (!mock && nrow(cs) && col %in% names(cs)) as.character(cs[[col]][1]) else NA_character_
    if (mock) "xx" else if (is.na(v) || !nzchar(v)) "Not recorded" else v
  }
  cfg <- function(x) if (mock) "xx" else as.character(x %||% "Not recorded")
  df <- data.frame(
    Field = c("Data source", "Data holder", "Source data release", "CDM release", "Common data model version",
              "Vocabulary version", "Study start date", "Study end date", "Data extraction date", "Small-cell suppression"),
    Value = c(cfg(config$cdm_database_name), val("cdm_holder"), val("source_release_date"), val("cdm_release_date"),
              val("cdm_version"), val("vocabulary_version"), cfg(config$study_start_date), cfg(config$study_end_date),
              cfg(config$extraction_date),
              sprintf("Counts from 1 to %d suppressed", as.integer(config$min_cell_count_applied %||% 5L) - 1L)),
    stringsAsFactors = FALSE)
  ft <- style_table(df, col_widths = c(2.2, 4.3),
                    footnote = "From the cdm_source table of the OMOP instance used for this analysis and the study's run settings.")
  flextable::align(ft, align = "left", part = "all")
}

# ============================================================================
# 3. Supplementary Table S2: computable phenotypes
# ============================================================================

#' One row per phenotype, grouped by section, in two columns. The left stacks the
#' name, its use in the study, ATLAS links, catalog status, one line per published
#' or related phenotype, and the codes. The right holds the clinical definition.
#' Stacking avoids long blank runs beside the definition; codes that would still
#' overrun it move to a row spanning both columns.
#'
#' Stops, rather than printing an incomplete table, when a phenotype lacks a
#' comparison with a REQUIRED_SOURCES library, a linked library entry has no
#' comparison line, a code set is missing, or a highlighted phrase is not in the
#' definition it belongs to.
#' @param inv From read_phenotype_inventory(). @param dir Folder with the inst/ files.
build_phenotype_table <- function(inv, dir = "inst") {
  if (is.null(inv)) return(style_table(data.frame(Note = "[TO BUILD: fill inst/phenotype_spec.csv and inst/phenotype_comparisons.csv, then run extras/build_phenotype_inventory.R]"), col_widths = 9))
  rd   <- function(f) .read_static(file.path(dir, f))
  spec <- rd("phenotype_spec.csv"); sc <- rd("phenotype_source_codes.csv"); xc <- rd("phenotype_exclusion_codes.csv")
  hl   <- rd("definition_highlights.csv"); cmp <- rd("phenotype_comparisons.csv")
  if (is.null(spec) || is.null(cmp)) stop(dir, "/ needs phenotype_spec.csv and phenotype_comparisons.csv")
  if (is.null(hl)) hl <- data.frame(phenotype = character(0), phrase = character(0), differs_from = character(0))
  hl$phrase <- caps_exclude(hl$phrase)
  n  <- nrow(inv)
  sp <- spec[match(inv$phenotype, spec$phenotype), ]
  if (anyNA(sp$phenotype)) stop("phenotype_inventory.csv is older than phenotype_spec.csv: rerun extras/build_phenotype_inventory.R")
  if (length(m <- setdiff(spec$phenotype, inv$phenotype))) stop("not in the inventory: ", m[1], ". Rerun extras/build_phenotype_inventory.R")
  for (f in list(hl, cmp)) if (length(m <- setdiff(f$phenotype, inv$phenotype))) stop("comparison or highlight for an unknown phenotype: ", m[1])

  # ---- Cross-reference checks --------------------------------------------------
  for (i in seq_len(n)) {
    ph <- inv$phenotype[i]; x <- cmp[cmp$phenotype == ph, ]
    if (length(m <- setdiff(REQUIRED_SOURCES, x$source))) stop("phenotype_comparisons.csv: no ", m[1], " line for ", ph)
    in_cat <- names(.pl_decisions(inv$ohdsi_pl[i])); in_cmp <- unlist(strsplit(x$entry_ref[x$source == "OHDSI"], ";\\s*"))
    if (length(m <- setdiff(in_cat, in_cmp))) stop("phenotype_comparisons.csv: OHDSI ", m[1], " is linked in the catalog but not described for ", ph)
    if (length(m <- setdiff(in_cmp, in_cat))) message("[report] ", ph, ": OHDSI ", paste(m, collapse = ", "), " is compared here but has no ohdsi_pl_links entry in the catalog")
    src <- unique(unlist(strsplit(hl$differs_from[hl$phenotype == ph], ";\\s*")))
    if (length(m <- setdiff(src, x$source[nzchar(x$comparison)]))) stop("highlight without a comparison line: ", ph, ", ", m[1])
  }

  # ---- Cell text ---------------------------------------------------------------
  set_keys <- lapply(strsplit(sp$set_keys, ";\\s*"), function(k) k[nzchar(k)])
  sys_lines <- function(x) paste(sprintf("%s: %s", x$code_system, x$codes_short), collapse = "\n")
  codes <- vapply(seq_len(n), function(i) {
    if (nzchar(sp$codes_note[i])) return(sp$codes_note[i])
    if (!length(set_keys[[i]])) return("[Code list not built]")
    # "key=Label" prints the label before that set's codes (phenotypes made of several sets).
    paste(vapply(strsplit(set_keys[[i]], "="), function(p) {
      x <- sc[sc$set_key == p[1], ]
      if (is.null(x) || !nrow(x)) stop("phenotype_source_codes.csv: no codes for set ", p[1], " (", inv$phenotype[i], ")")
      paste0(if (length(p) > 1) paste0(p[2], "\n"), sys_lines(x))
    }, ""), collapse = "\n")
  }, "")
  excl <- vapply(seq_len(n), function(i) {
    if (nzchar(sp$exclusion_note[i])) return(sp$exclusion_note[i])
    x <- xc[xc$set_key %in% sub("=.*$", "", set_keys[[i]]), ]
    if (is.null(x) || !nrow(x)) "" else sys_lines(x)
  }, "")
  # How each ATLAS entry compares with what this study ran. A documented divergence must say how.
  tag <- vapply(seq_len(n), function(i) {
    if (nzchar(sp$atlas_note[i])) return(sp$atlas_note[i])
    a <- inv$dvi_alignment[i]
    if (grepl("diverges", a) && nzchar(inv$dvi[i])) stop("phenotype_spec.csv: ", inv$phenotype[i], " diverges from its ATLAS entry: say how in atlas_note")
    if (grepl("ahead|gap", a)) "our definition is newer" else if (grepl("^matches", a)) "aligned" else "alignment not recorded"
  }, "")
  atlas <- ifelse(nzchar(inv$dvi), sprintf("%s (%s)", inv$dvi, tag), "none")
  own   <- nzchar(inv$study_definition)
  draft <- own & !nzchar(inv$definition_approved)
  def   <- caps_exclude(ifelse(own, paste0(inv$study_definition, ifelse(draft, " †", "")),
                               ifelse(nzchar(inv$clinical_definition), inv$clinical_definition, "[To draft]")))

  # Definition cell: highlighted phrases in bold, each followed by the source(s) it differs from.
  src_props <- officer::fp_text_lite(font.size = 7, color = "#7F3F00")
  def_par <- function(i) {
    h <- hl[hl$phenotype == inv$phenotype[i], ]
    if (!nrow(h)) return(flextable::as_paragraph(def[i]))
    at <- vapply(h$phrase, function(p) as.integer(regexpr(p, def[i], fixed = TRUE)), 1L)
    if (any(at < 1)) stop("highlight not found in the definition of ", inv$phenotype[i], ": ", h$phrase[at < 1][1])
    h <- h[order(at), ]; at <- sort(at); pos <- 1L; ch <- list()
    for (j in seq_along(at)) {
      if (at[j] < pos) stop("overlapping highlights: ", inv$phenotype[i])
      ch  <- c(ch, list(flextable::as_chunk(substr(def[i], pos, at[j] - 1L)), flextable::as_b(h$phrase[j]),
                        flextable::as_chunk(sprintf(" [%s]", gsub(";\\s*", ", ", h$differs_from[j])), props = src_props)))
      pos <- at[j] + nchar(h$phrase[j])
    }
    flextable::as_paragraph(list_values = c(ch, list(flextable::as_chunk(substr(def[i], pos, nchar(def[i]))))))
  }

  # Printed lines of a text in a column that fits `w` characters (8-point type: about 20 per inch).
  lines_in <- function(x, w) sum(ceiling(pmax(nchar(strsplit(x, "\n", fixed = TRUE)[[1]]), 1) / w))
  long <- vapply(seq_len(n), function(i) {
    x <- cmp[cmp$phenotype == inv$phenotype[i], ]
    left <- paste(c(inv$phenotype[i], paste("Use:", inv$use[i]), paste("ATLAS:", atlas[i], "| Catalog: verified"),
                    paste(x$source, x$entry_name, x$comparison), codes[i], excl[i]), collapse = "\n")
    lines_in(left, 80) - lines_in(def[i], 100) > WIDE_GAP
  }, TRUE)

  # ---- Row layout: section heading, phenotype, optional full-width code row ------
  lay <- do.call(rbind, lapply(unique(inv$section), function(s) {
    i <- which(inv$section == s)
    rbind(data.frame(kind = "section", i = i[1]),
          do.call(rbind, lapply(i, function(k) data.frame(kind = c("phenotype", if (long[k]) "codes"), i = k))))
  }))
  df <- data.frame(a = ifelse(lay$kind == "section", inv$section[lay$i], ifelse(lay$kind == "codes", codes[lay$i], inv$phenotype[lay$i])),
                   b = ifelse(lay$kind == "phenotype", def[lay$i], ""), stringsAsFactors = FALSE)
  names(df) <- c("Phenotype, identifiers and codes included", "Clinical definition")

  # ---- Notes under the table ------------------------------------------------------
  checked <- vapply(split(cmp, factor(cmp$source, unique(cmp$source))), function(x) {
    v <- unique(x$source_version[nzchar(x$source_version)]); d <- x$checked[nzchar(x$checked)]
    p <- c(if (length(v)) paste("version", paste(v, collapse = ", ")), if (length(d)) paste("last compared", max(d)))
    if (length(p)) sprintf("%s: %s", x$source[1], paste(p, collapse = ", ")) else ""
  }, "")
  checked <- paste(checked[nzchar(checked)], collapse = "; ")
  vocab <- function(x) if (is.null(x) || !nrow(x)) "" else sprintf(" (%s)", paste(unique(x$vocabulary_version), collapse = ", "))
  ft <- style_table(df, col_widths = c(4, 5), footnote = c(
    sprintf("ATLAS: %s concept sets and cohorts on %s; each ID links to its page (ATLAS may first ask the reader to accept a license). Aligned: the entry holds the codes this study used.", LAB_LABEL, ATLAS_NAME),
    paste0("OHDSI and CIPHER: the closest entries in the OHDSI Phenotype Library and the VA CIPHER library, and how each compares with this study's definition. Many library entries are pending peer review. Any other source named is a related phenotype from our own work.",
           if (nzchar(checked)) paste0(" ", checked, ".")),
    paste0("Clinical definitions come from the workspace phenotype catalog unless this study wrote its own. ",
           if (any(draft)) "† Draft definition, awaiting approval by the study lead. ",
           if (nrow(hl)) "Bold marks wording that differs from a published or related definition; the brackets name which one, and that source's line in the left column says how."),
    paste0("Codes: codes that map into the concept set the analysis ran (standard concepts with their descendants, minus exclusions)", vocab(sc),
           ". An asterisk stands for the stem and every code beneath it, and is used only where the set holds every billable code under the stem or names the ones it leaves out (\"except\"). Drugs are listed by RxNorm ingredient, or by dose where the dose defines the class."),
    "Excluded codes: codes that the included concepts would bring in and the exclusions remove. A phenotype without this line has none."))

  # ---- Fill the cells -------------------------------------------------------------
  code_chunks <- function(i, lead = "") c(
    list(flextable::as_b(paste0(lead, "Codes: ")), flextable::as_chunk(codes[i])),
    if (nzchar(excl[i])) list(flextable::as_b("\nExcluded codes: "), flextable::as_chunk(excl[i])))
  for (r in seq_len(nrow(lay))) {
    i <- lay$i[r]
    left <- switch(lay$kind[r],
      # The bracketed part of a section name prints in plain type.
      section   = { nm <- sub(" \\(.*$", "", df[[1]][r]); list(flextable::as_b(nm), flextable::as_chunk(substring(df[[1]][r], nchar(nm) + 1))) },
      codes     = code_chunks(i),
      phenotype = c(list(flextable::as_b(inv$phenotype[i]), flextable::as_b("\nUse: "), flextable::as_chunk(paste0(sub("\\.$", "", inv$use[i]), ".")), flextable::as_b("\nATLAS: ")),
                    atlas_link_chunks(atlas[i]),
                    list(flextable::as_chunk(sprintf("| Catalog: %s", ifelse(inv$status[i] == "gap", "not yet in catalog", inv$status[i])))),
                    comparison_chunks(cmp[cmp$phenotype == inv$phenotype[i], ], inv$ohdsi_pl[i]),
                    if (!long[i]) code_chunks(i, "\n")))
    ft <- flextable::compose(ft, i = r, j = 1, value = flextable::as_paragraph(list_values = left))
    if (lay$kind[r] == "phenotype") ft <- flextable::compose(ft, i = r, j = 2, value = def_par(i))
  }
  span <- which(lay$kind != "phenotype"); before_codes <- which(lay$kind == "codes") - 1L
  ft <- flextable::merge_h_range(ft, i = span, j1 = 1, j2 = 2)
  ft <- flextable::keep_with_next(ft, i = c(which(lay$kind == "section"), before_codes), value = TRUE, part = "body")
  # A light rule separates phenotypes, but not a phenotype from its own code row.
  rule <- setdiff(seq_len(nrow(lay) - 1L), before_codes)
  if (length(rule)) ft <- flextable::hline(ft, i = rule, border = officer::fp_border(color = "#BFBFBF", width = 0.5), part = "body")
  ft <- flextable::align(ft, align = "left", part = "all")
  ft <- flextable::fontsize(ft, size = 8, part = "body")
  ft <- flextable::padding(ft, padding.top = 2, padding.bottom = 2, part = "body")
  flextable::valign(ft, valign = "top", part = "body")
}

# ============================================================================
# 4. Supplementary Table S3: cohort and variable definitions
# ============================================================================

#' How the study uses each phenotype: index date, cohort criteria, follow-up,
#' outcomes, exposures and covariates, with their time windows.
#'
#' Reads inst/variable_definitions.csv, written by hand to match the analysis
#' repo's cohort JSON and extract. In `source`, "{Phenotype name}" is replaced by
#' that phenotype's ATLAS links from S2, so the two tables cannot disagree.
build_variable_table <- function(inv = read_phenotype_inventory(), path = "inst/variable_definitions.csv") {
  v <- .read_static(path)
  if (is.null(v) || !nrow(v)) return(style_table(data.frame(Note = "[TO WRITE: inst/variable_definitions.csv]"), col_widths = 9))
  keys <- unique(unlist(regmatches(v$source, gregexpr("\\{[^}]+\\}", v$source))))
  for (key in keys) {
    k <- match(gsub("[{}]", "", key), inv$phenotype)
    if (is.na(k)) stop("variable_definitions.csv: ", key, " is not a phenotype in the inventory")
    v$source <- gsub(key, if (nzchar(inv$dvi[k])) inv$dvi[k] else paste(inv$phenotype[k], "(Table S2)"), v$source, fixed = TRUE)
  }
  if (length(m <- setdiff(inv$phenotype, gsub("[{}]", "", keys))))
    message("[report] phenotypes no Table S3 row refers to: ", paste(m, collapse = "; "))
  rows <- do.call(rbind, lapply(unique(v$section), function(s)
    rbind(data.frame(a = s, b = "", c = "", head = TRUE),
          data.frame(a = v$variable, b = v$definition, c = v$source, head = FALSE)[v$section == s, ])))
  df <- rows[, 1:3]; names(df) <- c("Variable", "Operational definition", "Phenotype or source")
  ft <- style_table(df, col_widths = c(1.9, 5.0, 2.1), bold_rows = which(rows$head), indent_rows = which(!rows$head),
                    footnote = sprintf("Linked IDs: %s concept sets and cohorts on %s. Clinical definitions and codes are in Supplementary Table S2.", LAB_LABEL, ATLAS_NAME))
  ft <- flextable::merge_h_range(ft, i = which(rows$head), j1 = 1, j2 = 3)   # section headings span the table
  for (i in grep("[0-9]{6,} (concept set|cohort)", df[[3]]))
    ft <- flextable::compose(ft, i = i, j = 3, value = flextable::as_paragraph(list_values = atlas_link_chunks(df[[3]][i])))
  flextable::align(ft, j = 2:3, align = "left", part = "all")
}

# ============================================================================
# 5. The standard supplement
# ============================================================================

#' Add Supplementary Tables S1 to S3. The study's own tables start at S4.
#' S2 and S3 are wide, so they share a landscape section.
#' @param doc officer document. @param cs agg_cdm_source.csv or NULL. @param config Report config.
#' @return doc
add_standard_supplement <- function(doc, cs, config) {
  h2  <- function(doc, x) officer::body_add_par(doc, x, style = "heading 2")
  inv <- read_phenotype_inventory()
  doc <- officer::body_add_par(doc, "Supplementary material", style = "heading 1")
  doc <- h2(doc, "Supplementary Table S1. Source data")
  doc <- flextable::body_add_flextable(doc, build_data_source_table(cs, config))
  doc <- officer::body_end_section_portrait(doc)
  doc <- h2(doc, "Supplementary Table S2. Computable phenotypes: clinical definitions, codes, ATLAS entries and comparison with published phenotypes")
  doc <- flextable::body_add_flextable(doc, build_phenotype_table(inv))
  doc <- officer::body_add_break(doc)
  doc <- h2(doc, "Supplementary Table S3. Cohort and variable definitions")
  doc <- flextable::body_add_flextable(doc, build_variable_table(inv))
  officer::body_end_section_landscape(doc)
}
