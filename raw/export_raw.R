# TC-101 raw export
# Writes the five raw EDC files that every TC-101 program reads (SAS and R).
#
# Source : pharmaverseraw 0.1.1, the public CDISC pilot study (CDISCPILOT01)
#          as raw EDC exports. Credit: the pharmaverse community.
# Changes: STUDY is relabelled from CDISCPILOT01 to TC-101, and the dots in
#          column names (IT.AETERM) become underscores (IT_AETERM) so the same
#          names work in SAS. Nothing else is changed.
# Output : raw/ae.csv, dm.csv, ds.csv, ec.csv, vs.csv (gitignored)

source("common/setup.R")
load_pkgs("pharmaverseraw")

as_text <- function(x) {
  if (!is.numeric(x)) return(x)
  ifelse(is.na(x), NA_character_,
         ifelse(x == trunc(x), sprintf("%.0f", x), as.character(x)))
}

for (nm in c("ae", "dm", "ds", "ec", "vs")) {
  raw <- as.data.frame(getExportedValue("pharmaverseraw", paste0(nm, "_raw")))
  stopifnot(all(raw$STUDY == "CDISCPILOT01"))
  raw$STUDY <- tc101_studyid
  names(raw) <- gsub(".", "_", names(raw), fixed = TRUE)
  raw[] <- lapply(raw, as_text)
  out <- file.path("raw", paste0(nm, ".csv"))
  readr::write_csv(raw, out, na = "")
  back <- read_raw(nm)
  stopifnot(nrow(back) == nrow(raw), identical(names(back), names(raw)))
  message(sprintf("raw/%s.csv: %d rows, %d columns", nm, nrow(raw), ncol(raw)))
}
