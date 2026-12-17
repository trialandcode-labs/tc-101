# TC-101 SDTM DS (Disposition), R with sdtm.oak
# Input : raw/ds.csv, metadata/sdtm_ct.csv, sdtm/data/r/dm.xpt
# Output: sdtm/data/r/ds.xpt

source("common/setup.R")
load_pkgs("dplyr", "sdtm.oak")

ds_raw <- read_raw("ds") %>% generate_oak_id_vars(pat_var = "PATNUM", raw_src = "ds_raw")
study_ct <- read_ct()
dm <- read_xpt_tc("DM", layer = "sdtm")

# Three topic mappings: the randomization milestone, disposition events
# (both from IT_DSTERM), and other events written in the free-text field
# (OTHERSP).
ds_milestone <- ds_raw %>% filter(IT_DSDECOD %in% "Randomized")
ds_disposition <- ds_raw %>% filter(!is.na(IT_DSTERM), !IT_DSDECOD %in% "Randomized")

ds_ms <- assign_no_ct(raw_dat = ds_milestone, raw_var = "IT_DSTERM", tgt_var = "DSTERM", id_vars = oak_id_vars()) %>%
  assign_ct(raw_dat = ds_raw, raw_var = "IT_DSDECOD", tgt_var = "DSDECOD",
            ct_spec = study_ct, ct_clst = "C114118", id_vars = oak_id_vars()) %>%
  mutate(DSCAT = "PROTOCOL MILESTONE")

ds_event <- assign_no_ct(raw_dat = ds_disposition, raw_var = "IT_DSTERM", tgt_var = "DSTERM", id_vars = oak_id_vars()) %>%
  assign_ct(raw_dat = ds_raw, raw_var = "IT_DSDECOD", tgt_var = "DSDECOD",
            ct_spec = study_ct, ct_clst = "C66727", id_vars = oak_id_vars()) %>%
  mutate(DSCAT = "DISPOSITION EVENT")

ds_other <- assign_no_ct(raw_dat = ds_raw, raw_var = "OTHERSP", tgt_var = "DSTERM", id_vars = oak_id_vars()) %>%
  filter(!is.na(DSTERM)) %>%
  mutate(DSDECOD = toupper(DSTERM), DSCAT = "OTHER EVENT")

ds <- bind_rows(ds_ms, ds_event, ds_other) %>%
  assign_ct(raw_dat = ds_raw, raw_var = "INSTANCE", tgt_var = "VISIT",
            ct_spec = study_ct, ct_clst = "VISIT", id_vars = oak_id_vars()) %>%
  assign_ct(raw_dat = ds_raw, raw_var = "INSTANCE", tgt_var = "VISITNUM",
            ct_spec = study_ct, ct_clst = "VISITNUM", id_vars = oak_id_vars()) %>%
  assign_datetime(raw_dat = ds_raw, raw_var = c("DSDTCOL", "DSTMCOL"), tgt_var = "DSDTC",
                  raw_fmt = c("m-d-y", "H:M"), id_vars = oak_id_vars()) %>%
  assign_datetime(raw_dat = ds_raw, raw_var = "IT_DSSTDAT", tgt_var = "DSSTDTC",
                  raw_fmt = c("m-d-y"), id_vars = oak_id_vars()) %>%
  mutate(
    STUDYID  = tc101_studyid,
    DOMAIN   = "DS",
    USUBJID  = paste0("01-", patient_number),
    VISITNUM = as.numeric(VISITNUM),
    across(c(DSDTC, DSSTDTC), as.character)
  ) %>%
  derive_seq(tgt_var = "DSSEQ", rec_vars = c("USUBJID", "DSSTDTC", "DSCAT", "DSDECOD", "DSTERM")) %>%
  study_day(dm_domain = dm, tgdt = "DSSTDTC", study_day_var = "DSSTDY") %>%
  arrange(USUBJID, DSSEQ)

write_xpt_checked(ds, "DS", layer = "sdtm")
