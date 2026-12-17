# TC-101 Table 14.3.1 Treatment-Emergent Adverse Events by System Organ Class
# and Preferred Term (safety population), R with reporter
# Input : adam/data/r/adsl.xpt, adae.xpt
# Output: output/tables/t_ae_r.rtf, and the displayed cells
#         (output/tables/t_ae_cells_r.xpt) for the SAS-vs-R compare

source("common/setup.R")
load_pkgs("dplyr", "tidyr", "reporter")

columns <- c("Placebo", "Xanomeline Low Dose", "Xanomeline High Dose", "Total")

adsl <- read_xpt_tc("ADSL", layer = "adam") %>% filter(SAFFL == "Y")
adae <- read_xpt_tc("ADAE", layer = "adam") %>% filter(SAFFL == "Y", TRTEMFL == "Y")

# Each subject once in their arm and once in Total.
with_total <- function(df, arm) bind_rows(mutate(df, COLUMN = {{ arm }}), mutate(df, COLUMN = "Total"))
big_n <- adsl %>% with_total(TRT01A) %>% count(COLUMN, name = "N")
teae  <- adae %>% with_total(TRTA)

# Subjects counted once per row: any TEAE, per SOC, per SOC and PT.
counts <- bind_rows(
  teae %>% group_by(COLUMN) %>% summarise(n = n_distinct(USUBJID), .groups = "drop") %>%
    mutate(ROWTYPE = "ANY", AEBODSYS = "", AEDECOD = ""),
  teae %>% group_by(AEBODSYS, COLUMN) %>% summarise(n = n_distinct(USUBJID), .groups = "drop") %>%
    mutate(ROWTYPE = "SOC", AEDECOD = ""),
  teae %>% group_by(AEBODSYS, AEDECOD, COLUMN) %>% summarise(n = n_distinct(USUBJID), .groups = "drop") %>%
    mutate(ROWTYPE = "PT")
) %>%
  complete(nesting(ROWTYPE, AEBODSYS, AEDECOD), COLUMN = columns, fill = list(n = 0L)) %>%
  left_join(big_n, by = "COLUMN") %>%
  # Percentages are rounded the SAS way (halves away from zero).
  mutate(VALUE = if_else(n == 0, "0", sprintf("%d (%.1f)", n, round_sas(n / N * 100, 1))))

cells <- counts %>% select(ROWTYPE, AEBODSYS, AEDECOD, COLUMN, VALUE) %>%
  arrange(ROWTYPE, AEBODSYS, AEDECOD, COLUMN)
out <- out_dir("tables")
write_cells(cells, file.path(out, "t_ae_cells_r.xpt"), "TAE")

# Display: any TEAE first, then each SOC with its preferred terms indented.
display <- counts %>%
  mutate(
    ord = case_when(ROWTYPE == "ANY" ~ 0, TRUE ~ 1),
    label = case_when(
      ROWTYPE == "ANY" ~ "Subjects with at least one TEAE",
      ROWTYPE == "SOC" ~ AEBODSYS,
      TRUE             ~ paste0("   ", AEDECOD)
    )
  ) %>%
  select(ord, AEBODSYS, AEDECOD, label, COLUMN, VALUE) %>%
  pivot_wider(names_from = COLUMN, values_from = VALUE) %>%
  arrange(ord, AEBODSYS, AEDECOD) %>%
  select(label, all_of(columns))
names(display) <- c("label", "pbo", "low", "high", "tot")

n_of <- setNames(big_n$N, big_n$COLUMN)
# Widths add up to 8.8 in, inside the 9 in printable width of landscape letter
# with 1 in margins; any wider and reporter moves Total to its own unlabelled panel.
tbl <- create_table(display, first_row_blank = TRUE, borders = c("top", "bottom")) %>%
  define(label, label = "System Organ Class\n   Preferred Term", align = "left", width = 3.6) %>%
  define(pbo,  label = "Placebo",              n = n_of[["Placebo"]],              align = "center", width = 1.3) %>%
  define(low,  label = "Xanomeline Low Dose",  n = n_of[["Xanomeline Low Dose"]],  align = "center", width = 1.3) %>%
  define(high, label = "Xanomeline High Dose", n = n_of[["Xanomeline High Dose"]], align = "center", width = 1.3) %>%
  define(tot,  label = "Total",                n = n_of[["Total"]],                align = "center", width = 1.3)

rpt <- create_report(file.path(out, "t_ae_r.rtf"), output_type = "RTF",
                     orientation = "landscape", font = "Courier", font_size = 9) %>%
  titles("Table 14.3.1 Treatment-Emergent Adverse Events by System Organ Class and Preferred Term",
         "Safety Population, Study TC-101") %>%
  add_content(tbl) %>%
  footnotes("n (%) = number (percent) of subjects; a subject is counted once per row.",
            "TEAE: start on or after the first dose and up to 30 days after the last dose.")
res <- write_report(rpt)
message("output/tables/t_ae_r.rtf written")
