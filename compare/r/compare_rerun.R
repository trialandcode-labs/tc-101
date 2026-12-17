# TC-101 clean-rerun check: after rebuild.ps1 -Verify has deleted raw/*.csv,
# */data/ and output/ and rebuilt everything, every dataset, table cell file
# and figure data file is compared with the copy saved before the delete.
# Input : the snapshot folder in TC101_SNAPSHOT, the fresh build
# Output: output/compare/rerun.md
# Fails (stop) if anything differs or is missing.

source("common/setup.R")
load_pkgs("diffdf")

snap <- Sys.getenv("TC101_SNAPSHOT")
if (!nzchar(snap) || !dir.exists(snap)) stop("set TC101_SNAPSHOT to the folder saved before the clean rebuild")

old <- list.files(snap, pattern = "\\.xpt$", recursive = TRUE)
new <- list.files(".", pattern = "\\.xpt$", recursive = TRUE)
new <- new[grepl("^(sdtm/data|adam/data|output)/", new)]

rows <- lapply(union(old, new), function(f) {
  if (!f %in% new) return(data.frame(file = f, result = "missing after rerun"))
  if (!f %in% old) return(data.frame(file = f, result = "new in rerun"))
  a <- as.data.frame(haven::read_xpt(file.path(snap, f)))
  b <- as.data.frame(haven::read_xpt(f))
  d <- diffdf(a, b, suppress_warnings = TRUE)
  data.frame(file = f, result = if (length(d) == 0) "identical" else "DIFFERS")
})
res <- do.call(rbind, rows)
res <- res[order(res$file), ]

ok <- all(res$result == "identical")
md <- c(sprintf("Clean rerun on %s: raw/*.csv, sdtm/data/, adam/data/ and output/ were deleted, both sides were", format(Sys.Date())),
        "rebuilt from pharmaverseraw, and every transport file was compared with the copy from before the delete",
        "(RTF and PNG files carry a creation time and are not compared byte for byte).",
        "",
        "| File | Result |", "| --- | --- |",
        sprintf("| `%s` | %s |", res$file, res$result),
        "",
        if (ok) sprintf("**Result: all %d files identical.**", nrow(res)) else "**Result: DIFFERENCES FOUND.**")
writeLines(md, file.path(out_dir("compare"), "rerun.md"))
print(res, row.names = FALSE)
if (!ok) stop("clean rerun did not reproduce: ", paste(res$file[res$result != "identical"], collapse = ", "))
message("clean rerun: all ", nrow(res), " files identical")
