# =============================================================================
# R/report_helpers.R
#
# Study-specific report helpers only. Anything generic enough to be verified
# byte-identical across multiple report-repos belongs in omopReportToolkit
# instead — see that package's README ("What this is not") before adding a
# function here: if it has no study-specific branch (no clinical narrative,
# no score/cohort names, no per-study table shape), it likely belongs in the
# toolkit, not here.
#
# TODO [STUDY]: add your study's table/figure builders here (e.g. a cohort
# summary Table 1, a study-specific supplemental table). Call
# omopReportToolkit's exported helpers (.build_table1(), save_figure(),
# theme_manuscript(), .append_references_section(), etc.) rather than
# reimplementing them — see that package's README for the full list.
#
# This file is sourced by R/report_dispatch.R, which also loads
# omopReportToolkit for the generic functions above. Do not library() or
# source() a second time inside generate_report() — the dispatcher already
# did it once per render.
# =============================================================================

library(omopReportToolkit)

# ============================================================================
# 1. Formatting and input helpers (shared by every report)
# ============================================================================

`%||%` <- function(a, b) if (is.null(a) || length(a) == 0 || (length(a) == 1 && is.na(a))) b else a

#' Format a count: "xx" when NA (shell), "<k" when suppressed upstream
#' (written as the negative threshold), "withheld" for -1 (a larger count hidden
#' because it would reveal a small one), otherwise comma-formatted.
fmt_n <- function(n) {
  vapply(n, function(v) {
    if (is.na(v)) return("xx")
    if (v == -1) return("withheld")
    if (v < 0) return(paste0("<", abs(v)))
    formatC(v, format = "d", big.mark = ",")
  }, character(1))
}

#' Format a proportion in [0, 1] as a percentage with one decimal ("xx.x" if NA).
fmt_pct <- function(p) ifelse(is.na(p), "xx.x", formatC(100 * p, format = "f", digits = 1))

#' n (%) cell: "<k" alone when the count is suppressed.
fmt_n_pct <- function(n, p) {
  sup <- !is.na(n) & n < 0
  # A withheld denominator leaves the count without a percentage.
  ifelse(sup | (!is.na(n) & is.na(p)), fmt_n(n), paste0(fmt_n(n), " (", fmt_pct(p), ")"))
}

#' Median (p25-p75).
fmt_med_iqr <- function(m, q1, q3, digits = 0) {
  f <- function(x) ifelse(is.na(x), "xx", formatC(x, format = "f", digits = digits))
  paste0(f(m), " (", f(q1), "–", f(q3), ")")
}

#' Wilson score 95% confidence interval for a proportion.
#'
#' Chosen over the Wald interval because it stays inside [0, 1] and behaves
#' well for small proportions.
#'
#' @param x Events; @param n Denominator.
#' @return list(p, lcl, ucl); all NA when x or n is NA, suppressed (< 0) or n = 0.
wilson_ci <- function(x, n, z = stats::qnorm(0.975)) {
  if (is.na(x) || is.na(n) || x < 0 || n <= 0) return(list(p = NA, lcl = NA, ucl = NA))
  p <- x / n
  center <- (p + z^2 / (2 * n)) / (1 + z^2 / n)
  half   <- z * sqrt(p * (1 - p) / n + z^2 / (4 * n^2)) / (1 + z^2 / n)
  list(p = p, lcl = max(0, center - half), ucl = min(1, center + half))
}

#' Read an optional report-input CSV.
#'
#' @param report_inputs_dir Directory holding the report inputs, or NULL in mock mode.
#' @param name File name inside that directory.
#' @return A data frame, or NULL (the signal to render a shell).
read_input <- function(report_inputs_dir, name) {
  if (is.null(report_inputs_dir)) return(NULL)
  p <- file.path(report_inputs_dir, name)
  if (!file.exists(p)) {
    message("[report] ", name, " not found: rendering it as a shell")
    return(NULL)
  }
  utils::read.csv(p, stringsAsFactors = FALSE, check.names = FALSE)
}

#' Style a data frame as a manuscript flextable (Times New Roman 9 pt, bold
#' header, horizontal rules only), with an optional footnote.
style_table <- function(df, col_widths = NULL, footnote = NULL, indent_rows = integer(0), bold_rows = integer(0)) {
  ft <- flextable::flextable(df)
  ft <- flextable::font(ft, fontname = "Times New Roman", part = "all")
  ft <- flextable::fontsize(ft, size = 9, part = "all")
  ft <- flextable::bold(ft, part = "header")
  if (length(bold_rows)) ft <- flextable::bold(ft, i = bold_rows, part = "body")
  ft <- flextable::align(ft, j = seq_len(ncol(df))[-1], align = "center", part = "all")
  ft <- flextable::border_remove(ft)
  ft <- flextable::hline_top(ft, border = officer::fp_border(width = 1), part = "header")
  ft <- flextable::hline_bottom(ft, border = officer::fp_border(width = 0.75), part = "header")
  ft <- flextable::hline_bottom(ft, border = officer::fp_border(width = 1), part = "body")
  if (length(indent_rows)) ft <- flextable::padding(ft, i = indent_rows, j = 1, padding.left = 14)
  if (!is.null(col_widths)) {
    ft <- flextable::width(ft, j = seq_len(ncol(df)), width = rep_len(col_widths, ncol(df)))
  }
  if (!is.null(footnote)) {
    ft <- flextable::add_footer_lines(ft, footnote)
    ft <- flextable::fontsize(ft, size = 8, part = "footer")
    ft <- flextable::font(ft, fontname = "Times New Roman", part = "footer")
  }
  ft
}

# ============================================================================
# 2. Report file names: dated, never overwritten, older versions archived
# ============================================================================

#' Path for a new report, "<dir>/<stem>_<yyyymmdd>[_vN].docx": never a name already
#' used in <dir> or its archive/, so no version (it may hold comments) is overwritten.
next_report_path <- function(dir, stem, date = Sys.Date()) {
  base <- sprintf("%s_%s", stem, format(date, "%Y%m%d")); n <- 1; f <- paste0(base, ".docx")
  while (any(file.exists(file.path(dir, c(f, file.path("archive", f)))))) { n <- n + 1; f <- sprintf("%s_v%d.docx", base, n) }
  file.path(dir, f)
}

#' Move all but the newest version of each report ("<stem>_<yyyymmdd>[_vN].docx") in `dir`
#' to `dir`/archive. Moves only; an existing archived file is never replaced.
archive_old_reports <- function(dir) {
  f <- list.files(dir, "_[0-9]{8}(_v[0-9]+)?\\.docx$"); f <- f[!startsWith(f, "~$")]
  if (!length(f)) return(invisible(character(0)))
  part <- function(k) sub("^(.*)_([0-9]{8})(_v([0-9]+))?\\.docx$", k, f)
  v <- part("\\4"); v <- ifelse(nzchar(v), suppressWarnings(as.integer(v)), 1L)
  o <- order(part("\\1"), part("\\2"), v, decreasing = TRUE)
  old <- f[o][duplicated(part("\\1")[o])]
  old <- old[!file.exists(file.path(dir, "archive", old))]
  if (!length(old)) return(invisible(old))   # paste0() below would turn an empty list into one bogus name
  # A file open in Word has a lock file, "~$" plus its name without the first two letters: leave it until the next build.
  old <- old[!file.exists(file.path(dir, paste0("~$", substring(old, 3))))]
  if (!length(old)) return(invisible(old))
  dir.create(file.path(dir, "archive"), showWarnings = FALSE)
  ok <- file.rename(file.path(dir, old), file.path(dir, "archive", old))
  message("[report] moved ", sum(ok), " older version(s) to ", file.path(dir, "archive"))
  invisible(old[ok])
}

# ============================================================================
# 3. TODO [STUDY]: this study's own tables and figures
# ============================================================================
