# TC-101 SDTM EX (Exposure), built from the EC raw file, R with sdtm.oak
# Input : raw/ec.csv, metadata/sdtm_ct.csv, sdtm/data/r/dm.xpt
# Output: sdtm/data/r/ex.xpt

source("common/setup.R")
load_pkgs("dplyr", "sdtm.oak")

ec_raw <- read_raw("ec") %>% generate_oak_id_vars(pat_var = "PATNUM", raw_src = "ec_raw")
study_ct <- read_ct()
dm <- read_xpt_tc("DM", layer = "sdtm")

ex <- assign_no_ct(raw_dat = ec_raw, raw_var = "DRUGAD", tgt_var = "EXTRT", id_vars = oak_id_vars()) %>%
  assign_no_ct(raw_dat = ec_raw, raw_var = "IT_ECDSTXT", tgt_var = "EXDOSE", id_vars = oak_id_vars()) %>%
  assign_ct(raw_dat = ec_raw, raw_var = "IT_ECDOSU", tgt_var = "EXDOSU",
            ct_spec = study_ct, ct_clst = "C71620", id_vars = oak_id_vars()) %>%
  assign_ct(raw_dat = ec_raw, raw_var = "DOSFM", tgt_var = "EXDOSFRM",
            ct_spec = study_ct, ct_clst = "C66726", id_vars = oak_id_vars()) %>%
  assign_ct(raw_dat = ec_raw, raw_var = "DOSFRQ", tgt_var = "EXDOSFRQ",
            ct_spec = study_ct, ct_clst = "C71113", id_vars = oak_id_vars()) %>%
  assign_ct(raw_dat = ec_raw, raw_var = "IT_ECROUTE", tgt_var = "EXROUTE",
            ct_spec = study_ct, ct_clst = "C66729", id_vars = oak_id_vars()) %>%
  assign_ct(raw_dat = ec_raw, raw_var = "VISITNAME", tgt_var = "VISIT",
            ct_spec = study_ct, ct_clst = "VISIT", id_vars = oak_id_vars()) %>%
  assign_ct(raw_dat = ec_raw, raw_var = "VISITNAME", tgt_var = "VISITNUM",
            ct_spec = study_ct, ct_clst = "VISITNUM", id_vars = oak_id_vars()) %>%
  assign_datetime(raw_dat = ec_raw, raw_var = "IT_ECSTDAT", tgt_var = "EXSTDTC",
                  raw_fmt = c("dd-mmm-yyyy"), id_vars = oak_id_vars()) %>%
  assign_datetime(raw_dat = ec_raw, raw_var = "IT_ECENDAT", tgt_var = "EXENDTC",
                  raw_fmt = c("dd-mmm-yyyy"), id_vars = oak_id_vars()) %>%
  mutate(
    STUDYID  = tc101_studyid,
    DOMAIN   = "EX",
    USUBJID  = paste0("01-", patient_number),
    EXDOSE   = as.numeric(EXDOSE),
    VISITNUM = as.numeric(VISITNUM),
    across(c(EXSTDTC, EXENDTC), as.character)
  ) %>%
  derive_seq(tgt_var = "EXSEQ", rec_vars = c("USUBJID", "EXSTDTC")) %>%
  study_day(dm_domain = dm, tgdt = "EXSTDTC", study_day_var = "EXSTDY") %>%
  study_day(dm_domain = dm, tgdt = "EXENDTC", study_day_var = "EXENDY") %>%
  arrange(USUBJID, EXSEQ)

write_xpt_checked(ex, "EX", layer = "sdtm")
