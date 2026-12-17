# TC-101 shared R setup, sourced at the top of every R program.
# Run every program from the tc101/ folder (run_all.R does this).

tc101_studyid <- "TC-101"

# Package versions pinned for the whole series (series README, Versions).
tc101_pins <- c(
  dplyr = "1.2.1", tidyr = "1.3.2", haven = "2.5.5", labelled = "2.16.1",
  pharmaverseraw = "0.1.1", pharmaversesdtm = "1.5.0", pharmaverseadam = "1.4.0",
  sdtm.oak = "0.2.0", admiral = "1.5.0", gtsummary = "2.6.1", reporter = "1.5.0",
  diffdf = "1.1.2", logrx = "0.4.0"
)

check_pins <- function() {
  if (getRversion() != "4.6.0") stop("TC-101 is pinned to R 4.6.0, this is R ", getRversion())
  got <- vapply(names(tc101_pins), function(p) as.character(utils::packageVersion(p)), "")
  bad <- got != tc101_pins
  if (any(bad)) {
    stop("package versions differ from the series pins: ",
         paste0(names(got)[bad], " ", got[bad], " (pinned ", tc101_pins[bad], ")", collapse = ", "))
  }
  invisible(got)
}

# Attach packages. The only warning muffled is R's "package was built under
# R version x.y.z" notice (the binaries come from the company repository);
# every other warning still reaches the log.
load_pkgs <- function(...) {
  for (p in c(...)) {
    withCallingHandlers(
      suppressPackageStartupMessages(library(p, character.only = TRUE)),
      warning = function(w) {
        if (grepl("was built under R version", conditionMessage(w), fixed = TRUE)) {
          invokeRestart("muffleWarning")
        }
      }
    )
  }
}

# Raw files: every column is read as character, empty means missing.
read_raw <- function(name) {
  readr::read_csv(file.path("raw", paste0(name, ".csv")),
                  col_types = readr::cols(.default = readr::col_character()),
                  na = "", progress = FALSE)
}

# Study controlled terminology (shared with SAS).
read_ct <- function() {
  as.data.frame(readr::read_csv("metadata/sdtm_ct.csv",
                                col_types = readr::cols(.default = readr::col_character()),
                                na = "", progress = FALSE))
}

# Dataset specification (shared with SAS): order, label, type, length.
read_spec <- function(dataset) {
  spec <- utils::read.csv("metadata/tc101_spec.csv", stringsAsFactors = FALSE,
                          na.strings = "", colClasses = "character")
  spec <- spec[spec$dataset == dataset, ]
  spec$order <- as.integer(spec$order)
  spec$length <- as.integer(spec$length)
  spec[order(spec$order), ]
}

# Apply the spec: keep and order the variables, set labels, character
# lengths (XPT width) and the SAS date format. Stops on any mismatch.
apply_spec <- function(df, dataset) {
  spec <- read_spec(dataset)
  df <- as.data.frame(df)
  missing <- setdiff(spec$variable, names(df))
  if (length(missing)) stop(dataset, ": variables in spec but not in data: ", paste(missing, collapse = ", "))
  df <- df[spec$variable]
  for (i in seq_len(nrow(spec))) {
    v <- spec$variable[i]
    x <- df[[v]]
    if (spec$type[i] == "Char") {
      x <- as.character(x)
      if (any(nchar(x) > spec$length[i], na.rm = TRUE)) {
        stop(dataset, ".", v, ": value longer than the spec length ", spec$length[i])
      }
      attributes(x) <- NULL
      attr(x, "width") <- spec$length[i]
    } else if (identical(spec$format[i], "DATE9.")) {
      if (!inherits(x, "Date")) stop(dataset, ".", v, " should be a Date")
      x <- as.Date(as.numeric(x))
      attr(x, "format.sas") <- "DATE9"
    } else {
      if (!is.numeric(x)) stop(dataset, ".", v, " should be numeric")
      x <- as.numeric(x)
      attributes(x) <- NULL
    }
    attr(x, "label") <- spec$label[i]
    df[[v]] <- x
  }
  df
}

# Write a dataset as SAS transport (v5) and read it straight back to prove
# that names, labels, values and dates survived the trip.
write_xpt_checked <- function(df, dataset, layer, side = "r") {
  df <- apply_spec(df, dataset)
  dir <- file.path(layer, "data", side)
  dir.create(dir, showWarnings = FALSE, recursive = TRUE)
  path <- file.path(dir, paste0(tolower(dataset), ".xpt"))
  haven::write_xpt(df, path, version = 5, name = dataset)
  back <- as.data.frame(haven::read_xpt(path))
  stopifnot(identical(names(back), names(df)), nrow(back) == nrow(df))
  for (v in names(df)) {
    if (!identical(attr(back[[v]], "label"), attr(df[[v]], "label"))) stop("label lost on read-back: ", v)
    a <- df[[v]]; b <- back[[v]]
    if (is.character(a)) { a <- ifelse(is.na(a), "", a); b <- ifelse(is.na(b), "", b) }
    if (inherits(a, "Date") && !inherits(b, "Date")) stop("date lost on read-back: ", v)
    attributes(a) <- NULL; attributes(b) <- NULL
    if (!identical(a, b)) stop("value changed on read-back: ", dataset, ".", v)
  }
  message(sprintf("%s written to %s: %d rows, %d variables, read back identical",
                  dataset, path, nrow(df), ncol(df)))
  invisible(path)
}

read_xpt_tc <- function(dataset, layer, side = "r") {
  path <- file.path(layer, "data", side, paste0(tolower(dataset), ".xpt"))
  df <- as.data.frame(haven::read_xpt(path))
  # XPT has no NA for character: blank means missing.
  df[] <- lapply(df, function(x) if (is.character(x)) { y <- x; y[y == ""] <- NA; attributes(y) <- attributes(x); y } else x)
  df
}

# SAS-style rounding: halves go away from zero (SAS ROUND, gtsummary and
# cards::round5 all do this). Base R round() sends halves to even.
round_sas <- function(x, digits = 0) {
  trunc(abs(x) * 10^digits + 0.5 + sqrt(.Machine$double.eps)) / 10^digits * sign(x)
}

# Displayed table cells or figure data, saved for the SAS-vs-R compare.
write_cells <- function(df, path, name) {
  df <- as.data.frame(df)
  df[] <- lapply(df, function(x) { attributes(x) <- NULL; x })
  haven::write_xpt(df, path, version = 5, name = name)
  message(sprintf("%s: %d rows", path, nrow(df)))
  invisible(path)
}

out_dir <- function(...) {
  d <- file.path("output", ...)
  dir.create(d, showWarnings = FALSE, recursive = TRUE)
  d
}

# sdtm.oak::derive_study_day() returns the --DTC column it reads as a Date,
# which drops partial dates such as "2013". This wrapper calls it and puts
# the ISO 8601 text back.
study_day <- function(sdtm_in, dm_domain, tgdt, study_day_var, refdt = "RFXSTDTC") {
  iso <- as.character(sdtm_in[[tgdt]])
  same <- identical(sdtm_in, dm_domain)
  ref_iso <- as.character(sdtm_in[[refdt]])
  out <- sdtm.oak::derive_study_day(sdtm_in = sdtm_in, dm_domain = dm_domain, tgdt = tgdt,
                                    refdt = refdt, study_day_var = study_day_var)
  out[[tgdt]] <- iso
  if (same) out[[refdt]] <- ref_iso
  out
}
