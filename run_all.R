# TC-101: rebuild the R side from pharmaverseraw in one go.
#
#   Rscript run_all.R            build everything, then compare with SAS if
#                                run_all.sas has already built its side
#   Rscript run_all.R compare    only the compare step (after run_all.sas)
#   Rscript run_all.R <file.R>   run just the programs given
#
# Each program runs through logrx::axecute(), so every one has its own log in
# output/logs/r/. The run stops at the first program whose log shows an error
# or a warning. Package versions are checked against the series pins first.

args <- commandArgs(trailingOnly = TRUE)
file_arg <- grep("^--file=", commandArgs(FALSE), value = TRUE)
if (length(file_arg)) setwd(dirname(normalizePath(sub("^--file=", "", file_arg))))

source("common/setup.R")
pins <- check_pins()
load_pkgs("logrx")

build <- c(
  "raw/export_raw.R",
  "sdtm/r/dm.R", "sdtm/r/ae.R", "sdtm/r/ds.R", "sdtm/r/ex.R", "sdtm/r/vs.R",
  "adam/r/adsl.R", "adam/r/advs.R", "adam/r/adae.R",
  "tlg/r/t_dm.R", "tlg/r/t_ae.R", "tlg/r/f_sbp.R",
  "compare/r/round_demo.R", "compare/r/compare_pharmaverse.R"
)
compare <- c(
  "compare/r/compare_sas_r.R",
  "compare/r/check_rtf_ae.R",
  if (nzchar(Sys.getenv("TC101_SNAPSHOT"))) "compare/r/compare_rerun.R",
  "compare/r/compare_report.R"
)
sas_built <- file.exists("output/compare/round_demo_sas.xpt") &&
  file.exists("output/figures/f_sbp_data_sas.xpt")

programs <- if (length(args) == 0) {
  if (sas_built) c(build, compare) else build
} else if (identical(args, "compare")) {
  compare
} else {
  args
}

dir.create("output/logs/r", recursive = TRUE, showWarnings = FALSE)

# The "Errors:" and "Warnings:" sections of a logrx log must be empty.
log_problems <- function(log) {
  l <- readLines(log, warn = FALSE)
  section <- function(start, end) {
    i <- which(l == start)[1]
    j <- which(seq_along(l) > i & grepl(end, l))[1]
    body <- if (j > i + 1) l[(i + 1):(j - 1)] else character()
    trimws(body[nzchar(trimws(body))])
  }
  c(section("Errors:", "^Warnings:$"), section("Warnings:", "^-{10,}"))
}

for (p in programs) {
  log_name <- paste0(gsub("/", "_", sub("\\.R$", "", p)), ".log")
  cat(sprintf("%-36s ", p))
  axecute(p, log_name = log_name, log_path = "output/logs/r", quit_on_error = FALSE)
  problems <- log_problems(file.path("output/logs/r", log_name))
  if (length(problems)) {
    cat("FAILED\n")
    stop(p, ": see output/logs/r/", log_name, "\n", paste(problems, collapse = "\n"), call. = FALSE)
  }
  cat("ok\n")
}

if (length(args) == 0 && !sas_built) {
  cat("\nR side built. Next: run run_all.sas (SAS side + PROC COMPARE), then Rscript run_all.R compare\n")
}
cat(sprintf("\nR %s; %s\n", getRversion(), paste(names(pins), pins, collapse = ", ")))
