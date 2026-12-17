# TC-101 output-level check of the AE SOC/PT table: the cell compare proves
# SAS and R computed the same numbers, this proves both RTF files actually
# show all of them. Every row (any TEAE, each SOC, each PT) must appear in
# each RTF, in order, as one table row holding its label and all four
# treatment columns.
# Input : output/tables/t_ae_cells_r.xpt, t_ae_sas.rtf, t_ae_r.rtf
# Output: output/compare/rtf_ae_check.csv
# Fails (stop) if a row is missing, out of order, split or has other values.

source("common/setup.R")
load_pkgs("dplyr")

columns <- c("Placebo", "Xanomeline Low Dose", "Xanomeline High Dose", "Total")
squish <- function(x) gsub("\\s+", " ", trimws(x))

# The rows the table should show, from the cells both sides agree on.
cells <- as.data.frame(haven::read_xpt("output/tables/t_ae_cells_r.xpt"))
expected <- cells %>%
  mutate(COLUMN = factor(COLUMN, levels = columns)) %>%
  arrange(COLUMN) %>%
  group_by(ROWTYPE, AEBODSYS, AEDECOD) %>%
  summarise(values = list(VALUE), .groups = "drop") %>%
  mutate(
    ord = if_else(ROWTYPE == "ANY", 0, 1),
    label = case_when(ROWTYPE == "ANY" ~ "Subjects with at least one TEAE",
                      ROWTYPE == "SOC" ~ AEBODSYS,
                      TRUE ~ AEDECOD)
  ) %>%
  arrange(ord, AEBODSYS, AEDECOD)
expected_rows <- vapply(seq_len(nrow(expected)), function(i) {
  paste(squish(c(expected$label[i], expected$values[[i]])), collapse = " | ")
}, "")

# Table rows of an RTF file, each as its cells' plain text.
rtf_rows <- function(path) {
  rtf <- paste(readLines(path, warn = FALSE), collapse = "\n")
  rows <- strsplit(rtf, "\\\\row(?![a-z])", perl = TRUE)[[1]]
  lapply(rows, function(r) {
    pieces <- strsplit(r, "\\\\cell(?![a-z])", perl = TRUE)[[1]]
    if (length(pieces) < 2) return(character())
    txt <- pieces[-length(pieces)]
    txt <- gsub("\\{\\\\\\*[^{}]*\\}", "", txt, perl = TRUE)     # {\* ...} destinations
    txt <- gsub("\\\\line(?![a-z]) ?", " ", txt, perl = TRUE)  # wrapped text
    txt <- gsub("\\\\[a-z]+-?[0-9]* ?", "", txt, perl = TRUE)   # control words
    txt <- gsub("[{}\n]", "", txt)
    squish(txt)
  })
}

check <- function(side) {
  path <- file.path("output", "tables", paste0("t_ae_", side, ".rtf"))
  rows <- rtf_rows(path)
  # Body rows: five cells, not the column header (repeated on each page).
  body <- Filter(function(x) length(x) == 5 && !grepl("^System Organ Class", x[1]), rows)
  got <- vapply(body, paste, "", collapse = " | ")
  missing <- setdiff(expected_rows, got)
  extra <- setdiff(got, expected_rows)
  ok <- identical(got, expected_rows)
  if (!ok) {
    message(side, ": ", length(got), " body rows, expected ", length(expected_rows))
    if (length(missing)) message("  missing: ", paste(utils::head(missing, 10), collapse = "\n           "))
    if (length(extra)) message("  unexpected: ", paste(utils::head(extra, 10), collapse = "\n              "))
  }
  any_ok <- expected_rows[1] %in% got
  soc_ok <- sum(expected_rows[expected$ROWTYPE == "SOC"] %in% got)
  tibble::tibble(rtf = basename(path), rows_expected = length(expected_rows), rows_shown = length(got),
                 any_teae_row = any_ok,
                 soc_rows_shown = soc_ok,
                 soc_rows_expected = sum(expected$ROWTYPE == "SOC"),
                 identical = ok)
}

results <- bind_rows(check("sas"), check("r"))
readr::write_csv(results, file.path("output", "compare", "rtf_ae_check.csv"))
print(as.data.frame(results))
if (!all(results$identical)) {
  stop("AE table RTF does not show every row with its values: ",
       paste(results$rtf[!results$identical], collapse = ", "))
}
message("AE table: both RTF files show all ", length(expected_rows),
        " rows (any TEAE, every SOC, every PT) with all four treatment columns")
