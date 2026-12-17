# TC-101 vs pharmaverse: every R SDTM and ADaM dataset against the
# pharmaversesdtm 1.5.0 / pharmaverseadam 1.4.0 version of the same CDISC
# pilot data. Every difference (rows, variables, values) is listed, and each
# one must have an explanation in compare/pharmaverse_notes.csv.
# Input : sdtm/data/r/*.xpt, adam/data/r/*.xpt, compare/pharmaverse_notes.csv
# Output: output/compare/pharmaverse.md, output/compare/pharmaverse/*.csv
# Fails (stop) if a difference has no explanation.

source("common/setup.R")
load_pkgs("dplyr")

datasets <- list(
  DM   = list(layer = "sdtm", pkg = "pharmaversesdtm", keys = "USUBJID"),
  AE   = list(layer = "sdtm", pkg = "pharmaversesdtm", keys = c("USUBJID", "AETERM", "AESTDTC")),
  DS   = list(layer = "sdtm", pkg = "pharmaversesdtm", keys = c("USUBJID", "DSSEQ")),
  EX   = list(layer = "sdtm", pkg = "pharmaversesdtm", keys = c("USUBJID", "EXSEQ")),
  VS   = list(layer = "sdtm", pkg = "pharmaversesdtm", keys = c("USUBJID", "VSTESTCD", "VISITNUM", "VSTPTNUM", "VSDTC")),
  ADSL = list(layer = "adam", pkg = "pharmaverseadam", keys = "USUBJID"),
  ADVS = list(layer = "adam", pkg = "pharmaverseadam", keys = c("USUBJID", "PARAMCD", "VISITNUM", "ATPTN", "ADT", "AVISITN")),
  ADAE = list(layer = "adam", pkg = "pharmaverseadam", keys = c("USUBJID", "AETERM", "AESTDTC"))
)

notes <- utils::read.csv("compare/pharmaverse_notes.csv", stringsAsFactors = FALSE, colClasses = "character")

# Values compared as text: missing and blank are the same, dates as ISO.
as_text <- function(x) {
  if (inherits(x, "Date")) x <- format(x, "%Y-%m-%d")
  else if (inherits(x, "POSIXt")) x <- format(x, "%Y-%m-%dT%H:%M:%S")
  else if (is.numeric(x)) x <- ifelse(is.na(x), NA, format(signif(x, 12), scientific = FALSE, trim = TRUE, drop0trailing = TRUE))
  x <- as.character(x)
  x[is.na(x)] <- ""
  trimws(x)
}

# Unique row id: the keys plus a counter for repeated keys. Repeated keys are
# put in the same order on both sides by the values of the other columns.
row_id <- function(df, keys, tiebreak) {
  k <- do.call(paste, c(lapply(df[keys], as_text), sep = " | "))
  t <- if (length(tiebreak)) do.call(paste, c(lapply(df[tiebreak], as_text), sep = "|")) else ""
  o <- order(k, t, method = "radix")
  occ <- integer(length(k))
  occ[o] <- stats::ave(seq_along(o), k[o], FUN = seq_along)
  paste0(k, " #", occ)
}

out <- out_dir("compare", "pharmaverse")
summary_rows <- list()
md <- c("# TC-101 compared with pharmaverse", "",
        "Each TC-101 R dataset (STUDYID TC-101) against the pharmaverse version of the same CDISC pilot data",
        sprintf("(pharmaversesdtm %s, pharmaverseadam %s). Rows are matched on the keys shown.",
                utils::packageVersion("pharmaversesdtm"), utils::packageVersion("pharmaverseadam")),
        "Every difference is listed with its explanation; full value-level detail is in `pharmaverse/<dataset>_values.csv`.", "")
unexplained <- character()

explain <- function(ds, item) {
  hit <- notes$explanation[notes$dataset == ds & notes$item == item]
  if (length(hit) == 0) {
    unexplained <<- c(unexplained, paste0(ds, ".", item))
    return("**UNEXPLAINED**")
  }
  hit[1]
}

for (ds in names(datasets)) {
  cfg <- datasets[[ds]]
  ours <- read_xpt_tc(ds, layer = cfg$layer)
  theirs <- as.data.frame(getExportedValue(cfg$pkg, tolower(ds)))
  tiebreak <- setdiff(intersect(names(ours), names(theirs)), c(cfg$keys, "STUDYID", grep("SEQ$", names(ours), value = TRUE)))
  ours$.id <- row_id(ours, cfg$keys, tiebreak)
  theirs$.id <- row_id(theirs, cfg$keys, tiebreak)

  only_ours_rows <- setdiff(ours$.id, theirs$.id)
  only_theirs_rows <- setdiff(theirs$.id, ours$.id)
  vars_ours <- setdiff(names(ours), ".id")
  vars_theirs <- setdiff(names(theirs), ".id")
  only_ours_vars <- setdiff(vars_ours, vars_theirs)
  only_theirs_vars <- setdiff(vars_theirs, vars_ours)
  common <- intersect(vars_ours, vars_theirs)

  m <- inner_join(ours[c(".id", common)], theirs[c(".id", common)], by = ".id", suffix = c(".ours", ".theirs"))
  value_rows <- list()
  var_diffs <- list()
  for (v in setdiff(common, cfg$keys)) {
    a <- as_text(m[[paste0(v, ".ours")]])
    b <- as_text(m[[paste0(v, ".theirs")]])
    bad <- which(a != b)
    if (length(bad)) {
      value_rows[[v]] <- tibble::tibble(row = m$.id[bad], variable = v, tc101 = a[bad], pharmaverse = b[bad])
      ex <- utils::head(unique(paste0("`", a[bad], "` vs `", b[bad], "`")), 3)
      var_diffs[[v]] <- tibble::tibble(variable = v, rows = length(bad), examples = paste(ex, collapse = "; "))
    }
  }
  values <- bind_rows(value_rows)
  readr::write_csv(values, file.path(out, paste0(tolower(ds), "_values.csv")))
  readr::write_csv(tibble::tibble(row = c(only_ours_rows, only_theirs_rows),
                                  only_in = c(rep("TC-101", length(only_ours_rows)), rep("pharmaverse", length(only_theirs_rows)))),
                   file.path(out, paste0(tolower(ds), "_rows.csv")))
  var_diffs <- bind_rows(var_diffs)

  md <- c(md, sprintf("## %s (%s)", ds, cfg$pkg), "",
          sprintf("Keys: %s. Rows: TC-101 %d, pharmaverse %d, matched %d.",
                  paste(cfg$keys, collapse = ", "), nrow(ours), nrow(theirs), nrow(m)), "",
          "| Difference | Count | Examples | Explanation |", "| --- | --- | --- | --- |")
  add <- function(item, label, count, examples) {
    if (count > 0) {
      md <<- c(md, sprintf("| %s | %d | %s | %s |", label, count, gsub("\\|", "\\\\|", examples), explain(ds, item)))
      summary_rows[[length(summary_rows) + 1]] <<- tibble::tibble(dataset = ds, item = item, count = count)
    }
  }
  add("rows_only_tc101", "Rows only in TC-101", length(only_ours_rows), paste(utils::head(only_ours_rows, 2), collapse = "; "))
  add("rows_only_pharmaverse", "Rows only in pharmaverse", length(only_theirs_rows), paste(utils::head(only_theirs_rows, 2), collapse = "; "))
  add("vars_only_tc101", "Variables only in TC-101", length(only_ours_vars), paste(only_ours_vars, collapse = ", "))
  add("vars_only_pharmaverse", "Variables only in pharmaverse", length(only_theirs_vars), paste(only_theirs_vars, collapse = ", "))
  for (i in seq_len(nrow(var_diffs))) {
    add(var_diffs$variable[i], paste0("`", var_diffs$variable[i], "` values"), var_diffs$rows[i], var_diffs$examples[i])
  }
  md <- c(md, "")
}

summary_tbl <- bind_rows(summary_rows)
readr::write_csv(summary_tbl, file.path("output", "compare", "pharmaverse_summary.csv"))
writeLines(md, file.path("output", "compare", "pharmaverse.md"))
message("output/compare/pharmaverse.md written: ", nrow(summary_tbl), " differences listed")

if (length(unexplained)) {
  stop("differences without an explanation in compare/pharmaverse_notes.csv: ", paste(unexplained, collapse = ", "))
}
