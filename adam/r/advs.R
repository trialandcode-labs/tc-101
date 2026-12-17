# TC-101 ADaM ADVS (Vital Signs Analysis Dataset, BDS), R with admiral
# Input : sdtm/data/r/vs.xpt, adam/data/r/adsl.xpt
# Output: adam/data/r/advs.xpt
#
# Parameters: SYSBP, DIABP, PULSE. Baseline is the last non-missing value on
# or before the first dose, per parameter and time point. Change from
# baseline is derived for the scheduled post-baseline visits (Week 2-26).

source("common/setup.R")
load_pkgs("dplyr", "admiral")

vs <- read_xpt_tc("VS", layer = "sdtm")
adsl <- read_xpt_tc("ADSL", layer = "adam")

param_lookup <- tibble::tribble(
  ~VSTESTCD, ~PARAMCD, ~PARAM,                                  ~PARAMN,
  "SYSBP",   "SYSBP",  "Systolic Blood Pressure (mmHg)",        1,
  "DIABP",   "DIABP",  "Diastolic Blood Pressure (mmHg)",       2,
  "PULSE",   "PULSE",  "Pulse Rate (beats/min)",                3
)

advs <- vs %>%
  filter(VSTESTCD %in% param_lookup$VSTESTCD) %>%
  derive_vars_merged(
    dataset_add = adsl, by_vars = exprs(STUDYID, USUBJID),
    new_vars = exprs(TRTSDT, TRTEDT, TRT01P, TRT01PN, TRT01A, TRT01AN, SAFFL)
  ) %>%
  derive_vars_dt(dtc = VSDTC, new_vars_prefix = "A") %>%
  derive_vars_dy(reference_date = TRTSDT, source_vars = exprs(ADT)) %>%
  derive_vars_merged(dataset_add = param_lookup, by_vars = exprs(VSTESTCD),
                     new_vars = exprs(PARAMCD, PARAM, PARAMN)) %>%
  mutate(
    TRTP    = TRT01P, TRTPN = TRT01PN,
    TRTA    = TRT01A, TRTAN = TRT01AN,
    AVAL    = VSSTRESN,
    ATPT    = VSTPT,
    ATPTN   = VSTPTNUM,
    AVISIT  = case_when(
      VISIT == "BASELINE"        ~ "Baseline",
      grepl("^WEEK [0-9]+$", VISIT) ~ sub("WEEK", "Week", VISIT, fixed = TRUE),
      TRUE                       ~ NA_character_
    ),
    AVISITN = case_when(
      VISIT == "BASELINE"        ~ 0,
      grepl("^WEEK [0-9]+$", VISIT) ~ as.numeric(gsub("[^0-9]", "", VISIT)),
      TRUE                       ~ NA_real_
    )
  ) %>%
  restrict_derivation(
    derivation = derive_var_extreme_flag,
    args = params(
      by_vars = exprs(STUDYID, USUBJID, PARAMCD, ATPT),
      order = exprs(ADT, VSSEQ),
      new_var = ABLFL,
      mode = "last"
    ),
    filter = !is.na(AVAL) & !is.na(ADT) & !is.na(TRTSDT) & ADT <= TRTSDT
  ) %>%
  derive_var_base(by_vars = exprs(STUDYID, USUBJID, PARAMCD, ATPT), source_var = AVAL, new_var = BASE) %>%
  restrict_derivation(derivation = derive_var_chg, filter = AVISITN > 0) %>%
  restrict_derivation(derivation = derive_var_pchg, filter = AVISITN > 0) %>%
  derive_var_obs_number(
    new_var = ASEQ, by_vars = exprs(STUDYID, USUBJID),
    order = exprs(PARAMN, VSSEQ), check_type = "error"
  ) %>%
  arrange(USUBJID, ASEQ)

write_xpt_checked(advs, "ADVS", layer = "adam")
