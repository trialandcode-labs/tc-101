# TC-101 rounding demo (Ep 9): R round() sends halves to the even number,
# SAS ROUND sends them away from zero. Shown on a real TC-101 value: the
# median change from baseline in supine systolic blood pressure at Week 4,
# Xanomeline High Dose, is exactly -6.5.
# Input : adam/data/r/advs.xpt
# Output: output/compare/round_demo_r.csv, round_demo_r.xpt

source("common/setup.R")
load_pkgs("dplyr")

medians <- read_xpt_tc("ADVS", layer = "adam") %>%
  filter(SAFFL == "Y", PARAMCD == "SYSBP", ATPT == "AFTER LYING DOWN FOR 5 MINUTES",
         AVISITN > 0, !is.na(CHG)) %>%
  group_by(TRTA, TRTAN, AVISITN, AVISIT) %>%
  summarise(N = n(), MEDIAN = median(CHG), .groups = "drop") %>%
  # every median that ends in .5: the only values where the two rules differ
  filter(MEDIAN %% 1 == 0.5) %>%
  mutate(
    RROUND   = round(MEDIAN),       # base R: half to even
    SASROUND = round_sas(MEDIAN),   # SAS ROUND: half away from zero
    DIFFERS  = if_else(RROUND != SASROUND, "Y", "N")
  ) %>%
  arrange(TRTAN, AVISITN)

print(as.data.frame(medians))

# The test: the named value is -6.5, base R gives -6 and SAS gives -7.
demo <- medians %>% filter(TRTA == "Xanomeline High Dose", AVISIT == "Week 4")
stopifnot(nrow(demo) == 1, demo$MEDIAN == -6.5, demo$RROUND == -6, demo$SASROUND == -7)
# Halves with an even integer part differ, halves with an odd one do not.
stopifnot(all((medians$DIFFERS == "Y") == (trunc(medians$MEDIAN) %% 2 == 0)))

out <- out_dir("compare")
readr::write_csv(medians, file.path(out, "round_demo_r.csv"))
write_cells(medians %>% select(TRTA, TRTAN, AVISITN, AVISIT, N, MEDIAN, SASROUND),
            file.path(out, "round_demo_r.xpt"), "ROUND")
message(sprintf("Week 4, Xanomeline High Dose: median %.1f -> R round() %d, SAS ROUND %d",
                demo$MEDIAN, as.integer(demo$RROUND), as.integer(demo$SASROUND)))
