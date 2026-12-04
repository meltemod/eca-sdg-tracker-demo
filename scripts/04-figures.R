# 04-figures.R
#
# Save the static figures to outputs/figures/, each as a vector PDF and a
# 300 dpi PNG. The chart functions are in R/charts.R. The dashboard uses the
# same data and colors.
#
#   Rscript scripts/04-figures.R
#
# Outputs:
#   heatmap_position.pdf/.png         latest value of every country and indicator
#   status_2030.pdf/.png              status against the 2030 targets, both trend versions
#   trend_<code>.pdf/.png             one per indicator, all countries
#   profile_<iso3c>.pdf/.png          one per country

source(here::here("R", "charts.R"))

d <- load_tracker_data()

message("Heatmap and status")
save_figure(fig_position_heatmap(d), "heatmap_position", width = 10, height = 7.5)
save_figure(fig_status(d), "status_2030", width = 10, height = 7)

message("Trend charts")
for (code in d$indicators$indicator_code) {
  save_figure(fig_trend(d, code), str_glue("trend_{code}"), width = 11, height = 8.5)
}

message("Country profiles")
for (iso in d$countries$iso3c) {
  save_figure(fig_profile(d, iso), str_glue("profile_{iso}"), width = 11, height = 9)
}

n_files <- length(list.files(here::here(cfg$paths$outputs, "figures"), pattern = "\\.(pdf|png)$"))
message("Saved figures. outputs/figures/ now holds ", n_files, " PDF and PNG files.")
