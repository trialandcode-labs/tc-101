# TC-101 Table 14.1.1 Demographics (safety population), R with gtsummary
# Input : adam/data/r/adsl.xpt
# Output: output/tables/t_dm_r.rtf, t_dm_r.html, and the displayed cells
#         (output/tables/t_dm_cells_r.xpt) for the SAS-vs-R compare

source("common/setup.R")
load_pkgs("dplyr", "gtsummary")

arms <- c("Placebo", "Xanomeline Low Dose", "Xanomeline High Dose")

adsl <- read_xpt_tc("ADSL", layer = "adam") %>%
  filter(SAFFL == "Y") %>%
  mutate(
    TRT01A = factor(TRT01A, levels = arms),
    AGEGR1 = factor(AGEGR1, levels = c("<65", "65-80", ">80")),
    SEX    = factor(SEX, levels = c("F", "M"), labels = c("Female", "Male")),
    RACE   = factor(RACE, levels = c("AMERICAN INDIAN OR ALASKA NATIVE", "ASIAN",
                                     "BLACK OR AFRICAN AMERICAN", "WHITE")),
    ETHNIC = factor(ETHNIC, levels = c("HISPANIC OR LATINO", "NOT HISPANIC OR LATINO"))
  )

tbl <- adsl %>%
  tbl_summary(
    by = TRT01A,
    include = c(AGE, AGEGR1, SEX, RACE, ETHNIC),
    type = list(AGE ~ "continuous2"),
    statistic = list(
      AGE ~ c("{N_nonmiss}", "{mean} ({sd})", "{median}", "{min}, {max}"),
      all_categorical() ~ "{n} ({p}%)"
    ),
    digits = list(
      AGE ~ list(N_nonmiss = 0, mean = 1, sd = 2, median = 1, min = 0, max = 0),
      all_categorical() ~ list(n = 0, p = 1)
    ),
    label = list(AGE ~ "Age (years)", AGEGR1 ~ "Age group (years)", SEX ~ "Sex",
                 RACE ~ "Race", ETHNIC ~ "Ethnicity"),
    missing = "no"
  ) %>%
  add_overall(last = TRUE, col_label = "**Total**  \nN = {style_number(N)}") %>%
  add_stat_label(label = AGE ~ c("n", "Mean (SD)", "Median", "Min, Max")) %>%
  modify_header(label ~ "") %>%
  modify_caption("Table 14.1.1 Demographics (Safety Population), Study TC-101")

out <- out_dir("tables")
tbl %>% as_gt() %>% gt::gtsave(file.path(out, "t_dm_r.html"))
tbl %>% as_gt() %>% gt::gtsave(file.path(out, "t_dm_r.rtf"))

# Every displayed number, one row per cell, for the compare with SAS.
cols <- c(stat_1 = arms[1], stat_2 = arms[2], stat_3 = arms[3], stat_0 = "Total")
big_n <- adsl %>% count(TRT01A) %>%
  transmute(VARIABLE = "N", ROWLABEL = "N", COLUMN = as.character(TRT01A), VALUE = as.character(n))
cells <- tbl$table_body %>%
  select(VARIABLE = variable, ROWLABEL = label, all_of(names(cols))) %>%
  tidyr::pivot_longer(all_of(names(cols)), names_to = "COLUMN", values_to = "VALUE") %>%
  filter(!is.na(VALUE)) %>%
  mutate(COLUMN = unname(cols[COLUMN])) %>%
  bind_rows(big_n, tibble::tibble(VARIABLE = "N", ROWLABEL = "N", COLUMN = "Total",
                                  VALUE = as.character(nrow(adsl)))) %>%
  arrange(VARIABLE, ROWLABEL, COLUMN)
write_cells(cells, file.path(out, "t_dm_cells_r.xpt"), "TDM")
print(as.data.frame(cells))
