# TC-101 ADaM ADSL (Subject-Level Analysis Dataset), R with admiral
# Input : sdtm/data/r/dm.xpt, ex.xpt, ds.xpt
# Output: adam/data/r/adsl.xpt

source("common/setup.R")
load_pkgs("dplyr", "admiral")

dm <- read_xpt_tc("DM", layer = "sdtm")
ex <- read_xpt_tc("EX", layer = "sdtm")
ds <- read_xpt_tc("DS", layer = "sdtm")

# Treatment codes for the three arms.
trt_n <- c("Placebo" = 0, "Xanomeline Low Dose" = 54, "Xanomeline High Dose" = 81)

# A valid dose: any active dose, or a placebo patch.
ex_ext <- ex %>%
  derive_vars_dt(dtc = EXSTDTC, new_vars_prefix = "EXST") %>%
  derive_vars_dt(dtc = EXENDTC, new_vars_prefix = "EXEN") %>%
  mutate(VALID_DOSE = EXDOSE > 0 | (EXDOSE == 0 & grepl("PLACEBO", EXTRT, fixed = TRUE)))

ds_ext <- ds %>% derive_vars_dt(dtc = DSSTDTC, new_vars_prefix = "DSST")

adsl <- dm %>%
  select(-DOMAIN) %>%
  mutate(
    TRT01P  = ARM,
    TRT01PN = unname(trt_n[ARM]),
    TRT01A  = ACTARM,
    TRT01AN = unname(trt_n[ACTARM])
  ) %>%
  # first and last valid dose
  derive_vars_merged(
    dataset_add = ex_ext, by_vars = exprs(STUDYID, USUBJID),
    filter_add = VALID_DOSE & !is.na(EXSTDT),
    new_vars = exprs(TRTSDT = EXSTDT), order = exprs(EXSTDT, EXSEQ), mode = "first"
  ) %>%
  derive_vars_merged(
    dataset_add = ex_ext, by_vars = exprs(STUDYID, USUBJID),
    filter_add = VALID_DOSE & !is.na(EXENDT),
    new_vars = exprs(TRTEDT = EXENDT), order = exprs(EXENDT, EXSEQ), mode = "last"
  ) %>%
  derive_var_trtdurd() %>%
  # randomization date
  derive_vars_merged(
    dataset_add = ds_ext, by_vars = exprs(STUDYID, USUBJID),
    filter_add = DSDECOD == "RANDOMIZED",
    new_vars = exprs(RANDDT = DSSTDT)
  ) %>%
  # end of study: status, date and reason
  derive_vars_merged(
    dataset_add = ds_ext, by_vars = exprs(STUDYID, USUBJID),
    filter_add = DSCAT == "DISPOSITION EVENT",
    new_vars = exprs(
      EOSSTT = case_when(
        DSDECOD == "COMPLETED"      ~ "COMPLETED",
        DSDECOD == "SCREEN FAILURE" ~ NA_character_,
        TRUE                        ~ "DISCONTINUED"
      ),
      EOSDT = DSSTDT,
      DCSREAS = if_else(DSDECOD %in% c("COMPLETED", "SCREEN FAILURE"), NA_character_, DSDECOD)
    ),
    missing_values = exprs(EOSSTT = "ONGOING")
  ) %>%
  derive_vars_dt(dtc = DTHDTC, new_vars_prefix = "DTH") %>%
  # populations
  derive_var_merged_exist_flag(
    dataset_add = ex, by_vars = exprs(STUDYID, USUBJID),
    new_var = SAFFL,
    condition = EXDOSE > 0 | (EXDOSE == 0 & grepl("PLACEBO", EXTRT, fixed = TRUE)),
    false_value = "N", missing_value = "N"
  ) %>%
  mutate(
    ITTFL   = if_else(ARMCD == "Scrnfail", "N", "Y"),
    AGEGR1  = case_when(AGE < 65 ~ "<65", AGE <= 80 ~ "65-80", AGE > 80 ~ ">80"),
    AGEGR1N = case_when(AGE < 65 ~ 1, AGE <= 80 ~ 2, AGE > 80 ~ 3)
  ) %>%
  arrange(USUBJID)

write_xpt_checked(adsl, "ADSL", layer = "adam")
