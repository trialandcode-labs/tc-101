# TC-101 SDTM VS (Vital Signs), R with sdtm.oak
# Input : raw/vs.csv, metadata/sdtm_ct.csv, sdtm/data/r/dm.xpt
# Output: sdtm/data/r/vs.xpt
#
# Tests: SYSBP, DIABP, PULSE (as collected), HEIGHT (in -> cm) and
# WEIGHT (lb -> kg). Temperature is left out: the source mixes Celsius and
# Fahrenheit readings without a unit, and no episode needs it.

source("common/setup.R")
load_pkgs("dplyr", "sdtm.oak")

vs_raw <- read_raw("vs") %>% generate_oak_id_vars(pat_var = "PATNUM", raw_src = "vs_raw")
study_ct <- read_ct()
dm <- read_xpt_tc("DM", layer = "sdtm")

# One topic mapping per test: raw column, test code, test name, unit.
tests <- tibble::tribble(
  ~raw_var,             ~testcd,  ~test,                      ~orresu,
  "SYS_BP",             "SYSBP",  "Systolic Blood Pressure",  "mmHg",
  "DIA_BP",             "DIABP",  "Diastolic Blood Pressure", "mmHg",
  "PULSE",              "PULSE",  "Pulse Rate",               "beats/min",
  "IT_HEIGHT_VSORRES",  "HEIGHT", "Height",                   "in",
  "IT_WEIGHT",          "WEIGHT", "Weight",                   "LB"
)

map_test <- function(t) {
  hardcode_ct(raw_dat = vs_raw, raw_var = t$raw_var, tgt_var = "VSTESTCD", tgt_val = t$testcd,
              ct_spec = study_ct, ct_clst = "C66741") %>%
    filter(!is.na(VSTESTCD)) %>%
    hardcode_ct(raw_dat = vs_raw, raw_var = t$raw_var, tgt_var = "VSTEST", tgt_val = t$test,
                ct_spec = study_ct, ct_clst = "C67153", id_vars = oak_id_vars()) %>%
    assign_no_ct(raw_dat = vs_raw, raw_var = t$raw_var, tgt_var = "VSORRES", id_vars = oak_id_vars()) %>%
    hardcode_ct(raw_dat = vs_raw, raw_var = t$raw_var, tgt_var = "VSORRESU", tgt_val = t$orresu,
                ct_spec = study_ct, ct_clst = "C66770", id_vars = oak_id_vars())
}
vs <- bind_rows(lapply(split(tests, seq_len(nrow(tests))), map_test))

vs <- vs %>%
  assign_ct(raw_dat = vs_raw, raw_var = "SUBPOS", tgt_var = "VSPOS",
            ct_spec = study_ct, ct_clst = "C71148", id_vars = oak_id_vars()) %>%
  assign_ct(raw_dat = vs_raw, raw_var = "TMPTC", tgt_var = "VSTPT",
            ct_spec = study_ct, ct_clst = "TPT", id_vars = oak_id_vars()) %>%
  assign_ct(raw_dat = vs_raw, raw_var = "TMPTC", tgt_var = "VSTPTNUM",
            ct_spec = study_ct, ct_clst = "TPTNUM", id_vars = oak_id_vars()) %>%
  assign_ct(raw_dat = vs_raw, raw_var = "INSTANCE", tgt_var = "VISIT",
            ct_spec = study_ct, ct_clst = "VISIT", id_vars = oak_id_vars()) %>%
  assign_ct(raw_dat = vs_raw, raw_var = "INSTANCE", tgt_var = "VISITNUM",
            ct_spec = study_ct, ct_clst = "VISITNUM", id_vars = oak_id_vars()) %>%
  assign_datetime(raw_dat = vs_raw, raw_var = "VTLD", tgt_var = "VSDTC",
                  raw_fmt = c("dd-mmm-yyyy"), id_vars = oak_id_vars())

# Standard units: height in cm and weight in kg, rounded to 2 decimals.
# Nine heights in the source are already in centimetres (148.0 "in" would be
# 3.8 m), so a height of 100 or more is taken as cm and is not converted.
vs <- vs %>%
  mutate(
    STUDYID  = tc101_studyid,
    DOMAIN   = "VS",
    USUBJID  = paste0("01-", patient_number),
    VSORRESU = if_else(VSTESTCD == "HEIGHT" & as.numeric(VSORRES) >= 100, "cm", VSORRESU),
    VSSTRESN = case_when(
      VSTESTCD == "HEIGHT" & VSORRESU == "cm" ~ round(as.numeric(VSORRES), 2),
      VSTESTCD == "HEIGHT" ~ round(as.numeric(VSORRES) * 2.54, 2),
      VSTESTCD == "WEIGHT" ~ round(as.numeric(VSORRES) / 2.20462, 2),
      TRUE                 ~ as.numeric(VSORRES)
    ),
    VSSTRESC = if_else(VSTESTCD %in% c("HEIGHT", "WEIGHT"),
                       sprintf("%.2f", VSSTRESN), as.character(VSSTRESN)),
    VSSTRESU = case_when(VSTESTCD == "HEIGHT" ~ "cm", VSTESTCD == "WEIGHT" ~ "kg", TRUE ~ VSORRESU),
    VISITNUM = as.numeric(VISITNUM),
    VSTPTNUM = as.numeric(VSTPTNUM),
    VSDTC    = as.character(VSDTC)
  ) %>%
  arrange(USUBJID, VSTESTCD, VISITNUM, VSTPTNUM) %>%
  derive_seq(tgt_var = "VSSEQ", rec_vars = c("USUBJID", "VSTESTCD")) %>%
  study_day(dm_domain = dm, tgdt = "VSDTC", study_day_var = "VSDY") %>%
  arrange(USUBJID, VSSEQ)

write_xpt_checked(vs, "VS", layer = "sdtm")
