# TC-101 ADaM ADAE (Adverse Events Analysis Dataset, OCCDS), R with admiral
# Input : sdtm/data/r/ae.xpt, adam/data/r/adsl.xpt
# Output: adam/data/r/adae.xpt
#
# Start dates given as a year only are imputed to 1 January (ASTDTF = "M").
# Treatment-emergent: starts on or after the first dose and no later than
# 30 days after the last dose (or has no start date).

source("common/setup.R")
load_pkgs("dplyr", "admiral")

ae <- read_xpt_tc("AE", layer = "sdtm")
adsl <- read_xpt_tc("ADSL", layer = "adam")

adae <- ae %>%
  derive_vars_merged(
    dataset_add = adsl, by_vars = exprs(STUDYID, USUBJID),
    new_vars = exprs(TRTSDT, TRTEDT, TRTA = TRT01A, TRTAN = TRT01AN, SAFFL)
  ) %>%
  derive_vars_dt(dtc = AESTDTC, new_vars_prefix = "AST",
                 highest_imputation = "M", date_imputation = "first") %>%
  derive_vars_dt(dtc = AEENDTC, new_vars_prefix = "AEN") %>%
  derive_vars_dy(reference_date = TRTSDT, source_vars = exprs(ASTDT, AENDT)) %>%
  derive_var_trtemfl(
    start_date = ASTDT, end_date = AENDT,
    trt_start_date = TRTSDT, trt_end_date = TRTEDT, end_window = 30
  )

# First occurrence flags among treatment-emergent events: earliest start
# first, then AESEQ.
adae <- adae %>%
  restrict_derivation(
    derivation = derive_var_extreme_flag,
    args = params(by_vars = exprs(STUDYID, USUBJID),
                  order = exprs(ASTDT, AESEQ), new_var = AOCCFL, mode = "first"),
    filter = TRTEMFL == "Y"
  ) %>%
  restrict_derivation(
    derivation = derive_var_extreme_flag,
    args = params(by_vars = exprs(STUDYID, USUBJID, AEBODSYS),
                  order = exprs(ASTDT, AESEQ), new_var = AOCCSFL, mode = "first"),
    filter = TRTEMFL == "Y"
  ) %>%
  restrict_derivation(
    derivation = derive_var_extreme_flag,
    args = params(by_vars = exprs(STUDYID, USUBJID, AEBODSYS, AEDECOD),
                  order = exprs(ASTDT, AESEQ), new_var = AOCCPFL, mode = "first"),
    filter = TRTEMFL == "Y"
  ) %>%
  arrange(USUBJID, AESEQ)

write_xpt_checked(adae, "ADAE", layer = "adam")
