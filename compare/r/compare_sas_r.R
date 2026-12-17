# TC-101 double programming check, R side: every SAS dataset, table and
# figure number against the R one, with diffdf. Both sides are read from
# their transport files, so both went through the same XPT conversion.
# Input : sdtm|adam/data/{sas,r}/*.xpt, output/tables|figures|compare/*_{sas,r}.xpt
# Output: output/compare/diffdf/*.txt, output/compare/sas_vs_r_diffdf.csv
# Fails (stop) if any pair differs.

source("common/setup.R")
load_pkgs("dplyr", "diffdf")

pairs <- tibble::tribble(
  ~name,          ~sas,                                   ~r,                                   ~keys,
  "SDTM DM",      "sdtm/data/sas/dm.xpt",                 "sdtm/data/r/dm.xpt",                 "USUBJID",
  "SDTM AE",      "sdtm/data/sas/ae.xpt",                 "sdtm/data/r/ae.xpt",                 "USUBJID,AESEQ",
  "SDTM DS",      "sdtm/data/sas/ds.xpt",                 "sdtm/data/r/ds.xpt",                 "USUBJID,DSSEQ",
  "SDTM EX",      "sdtm/data/sas/ex.xpt",                 "sdtm/data/r/ex.xpt",                 "USUBJID,EXSEQ",
  "SDTM VS",      "sdtm/data/sas/vs.xpt",                 "sdtm/data/r/vs.xpt",                 "USUBJID,VSSEQ",
  "ADaM ADSL",    "adam/data/sas/adsl.xpt",               "adam/data/r/adsl.xpt",               "USUBJID",
  "ADaM ADVS",    "adam/data/sas/advs.xpt",               "adam/data/r/advs.xpt",               "USUBJID,ASEQ",
  "ADaM ADAE",    "adam/data/sas/adae.xpt",               "adam/data/r/adae.xpt",               "USUBJID,AESEQ",
  "Table DM",     "output/tables/t_dm_cells_sas.xpt",     "output/tables/t_dm_cells_r.xpt",     "VARIABLE,ROWLABEL,COLUMN",
  "Table AE",     "output/tables/t_ae_cells_sas.xpt",     "output/tables/t_ae_cells_r.xpt",     "ROWTYPE,AEBODSYS,AEDECOD,COLUMN",
  "Figure SBP",   "output/figures/f_sbp_data_sas.xpt",    "output/figures/f_sbp_data_r.xpt",    "TRTAN,AVISITN",
  "Rounding demo", "output/compare/round_demo_sas.xpt",   "output/compare/round_demo_r.xpt",    "TRTAN,AVISITN"
)

missing <- pairs$sas[!file.exists(pairs$sas)]
if (length(missing)) stop("SAS side not built yet (run run_all.sas first): ", paste(missing, collapse = ", "))

out <- out_dir("compare", "diffdf")
results <- lapply(seq_len(nrow(pairs)), function(i) {
  p <- pairs[i, ]
  sas <- as.data.frame(haven::read_xpt(p$sas))
  r   <- as.data.frame(haven::read_xpt(p$r))
  keys <- strsplit(p$keys, ",")[[1]]
  txt <- file.path(out, paste0(gsub(" ", "_", tolower(p$name)), ".txt"))
  d <- diffdf(base = sas, compare = r, keys = keys, suppress_warnings = TRUE, file = txt)
  tibble::tibble(comparison = p$name, sas_rows = nrow(sas), r_rows = nrow(r),
                 variables = ncol(sas), identical = length(d) == 0,
                 report = basename(txt))
})
results <- bind_rows(results)
readr::write_csv(results, file.path("output", "compare", "sas_vs_r_diffdf.csv"))
print(as.data.frame(results))

if (!all(results$identical)) {
  stop("SAS and R differ: ", paste(results$comparison[!results$identical], collapse = ", "),
       " (see output/compare/diffdf/)")
}
message("diffdf: SAS and R agree on all ", nrow(results), " comparisons")
