# TC-101 SDTM AE (Adverse Events), R with sdtm.oak
# Input : raw/ae.csv, metadata/sdtm_ct.csv, sdtm/data/r/dm.xpt
# Output: sdtm/data/r/ae.xpt

source("common/setup.R")
load_pkgs("dplyr", "sdtm.oak")

ae_raw <- read_raw("ae") %>%
  # assign_ct() skips the terminology when the raw and SDTM names are the
  # same (AESCAN -> AESCAN), so give those two raw columns their own names.
  rename(RAW_AESCAN = AESCAN, RAW_AESOD = AESOD) %>%
  generate_oak_id_vars(pat_var = "PATNUM", raw_src = "ae_raw")
study_ct <- read_ct()
dm <- read_xpt_tc("DM", layer = "sdtm")

# Topic variable first, then its qualifiers. Yes/No flags all use C66742.
ae <- assign_no_ct(raw_dat = ae_raw, raw_var = "IT_AETERM", tgt_var = "AETERM", id_vars = oak_id_vars())

ct_maps <- list(
  c("AEOUTCOME", "AEOUT", "C66768"), c("IT_AESEV", "AESEV", "C66769"),
  c("IT_AESER", "AESER", "C66742"),  c("IT_AEREL", "AEREL", "AEREL"),
  c("RAW_AESCAN", "AESCAN", "C66742"), c("AESCNO", "AESCONG", "C66742"),
  c("AEDIS", "AESDISAB", "C66742"),  c("IT_AESDTH", "AESDTH", "C66742"),
  c("IT_AESHOSP", "AESHOSP", "C66742"), c("IT_AESLIFE", "AESLIFE", "C66742"),
  c("RAW_AESOD", "AESOD", "C66742")
)
for (m in ct_maps) {
  ae <- assign_ct(ae, raw_dat = ae_raw, raw_var = m[1], tgt_var = m[2],
                  ct_spec = study_ct, ct_clst = m[3], id_vars = oak_id_vars())
}

# Dates: complete m/d/y dates, or a year on its own (kept as a partial date).
ae <- ae %>%
  assign_no_ct(raw_dat = ae_raw, raw_var = "IT_AEACN", tgt_var = "AEACN", id_vars = oak_id_vars()) %>%
  assign_datetime(raw_dat = ae_raw, raw_var = "AEDTCOL", tgt_var = "AEDTC",
                  raw_fmt = c("m/d/y"), id_vars = oak_id_vars()) %>%
  assign_datetime(raw_dat = ae_raw, raw_var = "IT_AESTDAT", tgt_var = "AESTDTC",
                  raw_fmt = list(c("m/d/y", "y")), id_vars = oak_id_vars()) %>%
  assign_datetime(raw_dat = ae_raw, raw_var = "IT_AEENDAT", tgt_var = "AEENDTC",
                  raw_fmt = c("m/d/y"), id_vars = oak_id_vars())

# Coded terms come straight from the raw file (already MedDRA-coded).
coded <- ae_raw %>%
  transmute(oak_id, raw_source, patient_number,
            AELLT, AELLTCD = as.numeric(AELLTCD), AEDECOD, AEPTCD = as.numeric(AEPTCD),
            AEHLT, AEHLTCD = as.numeric(AEHLTCD), AEHLGT, AEHLGTCD = as.numeric(AEHLGTCD),
            AEBODSYS, AEBDSYCD = as.numeric(AEBDSYCD), AESOC, AESOCCD = as.numeric(AESOCCD))

ae <- ae %>%
  left_join(coded, by = oak_id_vars()) %>%
  mutate(
    STUDYID = tc101_studyid,
    DOMAIN  = "AE",
    USUBJID = paste0("01-", patient_number),
    AETERM  = toupper(AETERM),
    across(c(AEDTC, AESTDTC, AEENDTC), as.character)
  ) %>%
  derive_seq(tgt_var = "AESEQ", rec_vars = c("USUBJID", "AETERM")) %>%
  study_day(dm_domain = dm, tgdt = "AESTDTC", study_day_var = "AESTDY") %>%
  study_day(dm_domain = dm, tgdt = "AEENDTC", study_day_var = "AEENDY") %>%
  arrange(USUBJID, AESEQ)

write_xpt_checked(ae, "AE", layer = "sdtm")
