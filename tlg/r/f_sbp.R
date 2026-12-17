# TC-101 Figure 14.2.1 Mean change from baseline in systolic blood pressure
# (supine, after lying down for 5 minutes) by visit and arm, safety population.
# R, base graphics.
# Input : adam/data/r/advs.xpt
# Output: output/figures/f_sbp_r.png, and the plotted numbers
#         (output/figures/f_sbp_data_r.xpt) for the SAS-vs-R compare

source("common/setup.R")
load_pkgs("dplyr")

arms <- c("Placebo", "Xanomeline Low Dose", "Xanomeline High Dose")

plot_data <- read_xpt_tc("ADVS", layer = "adam") %>%
  filter(SAFFL == "Y", PARAMCD == "SYSBP", ATPT == "AFTER LYING DOWN FOR 5 MINUTES",
         AVISITN > 0, !is.na(CHG)) %>%
  group_by(TRTA, TRTAN, AVISITN, AVISIT) %>%
  summarise(N = n(), MEAN = mean(CHG), .groups = "drop") %>%
  arrange(TRTAN, AVISITN)

out <- out_dir("figures")
write_cells(plot_data, file.path(out, "f_sbp_data_r.xpt"), "FSBP")

png(file.path(out, "f_sbp_r.png"), width = 1600, height = 1000, res = 150)
par(mar = c(5, 5, 4, 2))
visits <- sort(unique(plot_data$AVISITN))
plot(NA, xlim = range(visits), ylim = range(c(0, plot_data$MEAN)) + c(-1, 1),
     xaxt = "n", xlab = "Week", ylab = "Mean change from baseline (mmHg)",
     main = "Systolic blood pressure, supine: mean change from baseline\nSafety population, Study TC-101")
axis(1, at = visits)
abline(h = 0, col = "grey70", lty = 2)
colours <- c("#1b6ca8", "#e08e0b", "#2a9d5c")
for (i in seq_along(arms)) {
  d <- plot_data[plot_data$TRTA == arms[i], ]
  lines(d$AVISITN, d$MEAN, type = "b", pch = 16, lwd = 2, col = colours[i])
}
legend("bottomleft", legend = arms, col = colours, lwd = 2, pch = 16, bty = "n")
invisible(dev.off())
message("output/figures/f_sbp_r.png written")
