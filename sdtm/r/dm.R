# TC-101 SDTM DM (Demographics), R with sdtm.oak
# Input : raw/dm.csv, raw/ec.csv, raw/ds.csv, metadata/sdtm_ct.csv
# Output: sdtm/data/r/dm.xpt

source("common/setup.R")
load_pkgs("dplyr", "sdtm.oak")

dm_raw <- read_raw("dm") %>% generate_oak_id_vars(pat_var = "PATNUM", raw_src = "dm_raw")
ec_raw <- read_raw("ec") %>% generate_oak_id_vars(pat_var = "PATNUM", raw_src = "ec_raw")
ds_raw <- read_raw("ds") %>% generate_oak_id_vars(pat_var = "PATNUM", raw_src = "ds_raw")
study_ct <- read_ct()

# Reference dates: where each one comes from (TC-101 spec).
# RFPENDTC reads DS twice: with the collection time, and the date alone,
# because oak_cal_ref_dates() skips a date whose time is missing.
ref_date_conf_df <- tibble::tribble(
  ~raw_dataset_name, ~date_var,    ~time_var,     ~dformat,      ~tformat,      ~sdtm_var_name,
  "ec_raw",          "IT_ECSTDAT", NA_character_, "dd-mmm-yyyy", NA_character_, "RFSTDTC",
  "ec_raw",          "IT_ECENDAT", NA_character_, "dd-mmm-yyyy", NA_character_, "RFENDTC",
  "ec_raw",          "IT_ECSTDAT", NA_character_, "dd-mmm-yyyy", NA_character_, "RFXSTDTC",
  "ec_raw",          "IT_ECENDAT", NA_character_, "dd-mmm-yyyy", NA_character_, "RFXENDTC",
  "dm_raw",          "IC_DT",      NA_character_, "mm/dd/yyyy",  NA_character_, "RFICDTC",
  "ds_raw",          "DSDTCOL",    "DSTMCOL",     "mm-dd-yyyy",  "H:M",         "RFPENDTC",
  "ds_raw",          "DSDTCOL",    NA_character_, "mm-dd-yyyy",  NA_character_, "RFPENDTC",
  "ds_raw",          "DEATHDT",    NA_character_, "mm/dd/yyyy",  NA_character_, "DTHDTC"
)
raw_source <- list(dm_raw = dm_raw, ec_raw = ec_raw, ds_raw = ds_raw)

dm <- dm_raw %>%
  select(oak_id, raw_source, patient_number) %>%
  assign_no_ct(raw_dat = dm_raw, raw_var = "IT_AGE", tgt_var = "AGE", id_vars = oak_id_vars()) %>%
  hardcode_ct(raw_dat = dm_raw, raw_var = "IT_AGE", tgt_var = "AGEU", tgt_val = "Year",
              ct_spec = study_ct, ct_clst = "C66781", id_vars = oak_id_vars()) %>%
  assign_ct(raw_dat = dm_raw, raw_var = "IT_SEX", tgt_var = "SEX",
            ct_spec = study_ct, ct_clst = "C66731", id_vars = oak_id_vars()) %>%
  assign_ct(raw_dat = dm_raw, raw_var = "IT_ETHNIC", tgt_var = "ETHNIC",
            ct_spec = study_ct, ct_clst = "C66790", id_vars = oak_id_vars()) %>%
  assign_ct(raw_dat = dm_raw, raw_var = "IT_RACE", tgt_var = "RACE",
            ct_spec = study_ct, ct_clst = "C74457", id_vars = oak_id_vars()) %>%
  assign_ct(raw_dat = dm_raw, raw_var = "PLANNED_ARM", tgt_var = "ARM",
            ct_spec = study_ct, ct_clst = "ARM", id_vars = oak_id_vars()) %>%
  assign_no_ct(raw_dat = dm_raw, raw_var = "PLANNED_ARMCD", tgt_var = "ARMCD", id_vars = oak_id_vars()) %>%
  assign_ct(raw_dat = dm_raw, raw_var = "ACTUAL_ARM", tgt_var = "ACTARM",
            ct_spec = study_ct, ct_clst = "ARM", id_vars = oak_id_vars()) %>%
  assign_no_ct(raw_dat = dm_raw, raw_var = "ACTUAL_ARMCD", tgt_var = "ACTARMCD", id_vars = oak_id_vars()) %>%
  assign_datetime(raw_dat = dm_raw, raw_var = "COL_DT", tgt_var = "DMDTC",
                  raw_fmt = c("m/d/y"), id_vars = oak_id_vars())

for (v in c("RFSTDTC", "RFENDTC", "RFXSTDTC", "RFXENDTC", "RFICDTC", "RFPENDTC", "DTHDTC")) {
  dm <- oak_cal_ref_dates(dm, der_var = v,
                          min_max = if (v %in% c("RFENDTC", "RFXENDTC", "RFPENDTC")) "max" else "min",
                          ref_date_config_df = ref_date_conf_df, raw_source = raw_source)
}

dm <- dm %>%
  mutate(
    STUDYID  = tc101_studyid,
    DOMAIN   = "DM",
    USUBJID  = paste0("01-", patient_number),
    SUBJID   = substr(patient_number, 5, 8),
    SITEID   = substr(patient_number, 1, 3),
    AGE      = as.numeric(AGE),
    COUNTRY  = dm_raw$COUNTRY[match(oak_id, dm_raw$oak_id)],
    DTHFL    = if_else(is.na(DTHDTC), NA_character_, "Y"),
    across(c(DMDTC, starts_with("RF"), DTHDTC), as.character)
  ) %>%
  study_day(., dm_domain = ., tgdt = "DMDTC", study_day_var = "DMDY") %>%
  arrange(USUBJID)

write_xpt_checked(dm, "DM", layer = "sdtm")
