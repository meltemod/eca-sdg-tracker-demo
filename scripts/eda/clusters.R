# eda/clusters.R
#
# Exploratory analysis. Not part of the pipeline, and the dashboard does not
# use it.
#
# The analysis plan asked for a fourth layer: group the countries by their
# development profile with k-means, and say which group needs what kind of
# support. This script runs that analysis as planned. The results give only
# weak evidence that the countries form groups, so we do not report the
# groups in the analysis or the dashboard. The reasons:
#
#   1. The groups are weak. Two groups give the highest mean silhouette width,
#      and it is only 0.28. Three to six groups give 0.24 to 0.26. The
#      silhouette width runs from -1 to 1 and compares how close a country is
#      to its own group with how close it is to the nearest other group.
#      Kaufman and Rousseeuw (1990, Finding Groups in Data) read 0.26 to 0.50
#      as a weak structure that could be artificial, and 0.25 or less as no
#      substantial structure. So the countries do not fall into clear groups.
#   2. The groups mostly repeat geography. Group 1 is the Western Balkans,
#      Armenia, Georgia, Belarus and Turkiye. Group 2 is Central Asia,
#      Azerbaijan and Moldova. A reader learns little that they did not know.
#   3. The indicator that separates the groups most can mislead. Group 2 has
#      low youth unemployment. In Central Asia, a low rate can come from
#      informal work and low labor force participation, not from good jobs.
#      The values are also ILO modeled estimates. Read as "lower is better",
#      the chart makes group 2 look better than it may be.
#   4. With groups this weak, the results cannot support a claim about which
#      group needs what kind of support, which is what the plan wanted the
#      groups for.
#
# The numbers above are from the data accessed on 2026-12-04. Run the script
# to see them for the current data in outputs/eda/cluster_k_selection.csv.
#
#   Rscript scripts/eda/clusters.R
#
# Reads data/processed/eca_sdg_analysis.csv, which scripts/03-analysis.R
# writes. The settings are under analysis$clustering in config.yml.
#
# Outputs, in outputs/eda/:
#   country_clusters.csv     one row per country
#   cluster_profiles.csv     one row per group x indicator
#   cluster_k_selection.csv  one row per number of groups
#   cluster_groups.pdf/.png  the groups on the two indicators that separate them most

source(here::here("R", "charts.R"))

ccfg <- cfg$analysis$clustering
out_dir <- here::here(cfg$paths$outputs, "eda")
dir.create(out_dir, showWarnings = FALSE, recursive = TRUE)

d <- load_tracker_data()

# Latest values, one row per country x indicator. The latest value is the
# same in both trend versions, so either version works.
latest_only <- d$analysis |> filter(trend_version == default_version)

# "Goodness" turns a value into a score where higher always means better.
# For "target" indicators, the score is minus the distance from the target.
goodness <- function(value, better, target) {
  case_when(
    better == "higher" ~ value,
    better == "lower"  ~ -value,
    better == "target" ~ -abs(value - target)
  )
}

# ---- k-means on the latest values -----------------------------------------
cl_ind <- setdiff(d$indicators$indicator_code, unlist(ccfg$exclude_indicators))

latest_wide <- latest_only |>
  filter(indicator_code %in% cl_ind) |>
  # Primary completion is a gross rate. Cap it at 100, so that a value above
  # 100 does not count as better than 100.
  left_join(select(d$indicators, indicator_code, cap), by = "indicator_code") |>
  mutate(value_capped = if_else(is.na(cap), latest_value, pmin(latest_value, cap)),
         score = goodness(value_capped, better, target)) |>
  select(iso3c, country, indicator_code, score) |>
  pivot_wider(names_from = indicator_code, values_from = score)

# Leave out countries with too many gaps, then indicators with any gap left.
miss_share <- rowMeans(is.na(latest_wide[cl_ind]))
cl_countries <- latest_wide[miss_share <= ccfg$max_missing_share_country, ]
cl_used <- cl_ind[colSums(is.na(cl_countries[cl_ind])) == 0]
x <- scale(as.matrix(cl_countries[cl_used]))
rownames(x) <- cl_countries$iso3c

k_values <- seq(ccfg$k_range[[1]], min(ccfg$k_range[[2]], nrow(x) - 1))
fits <- map(k_values, \(k) {
  set.seed(ccfg$seed)
  kmeans(x, centers = k, nstart = ccfg$nstart)
})
k_selection <- tibble(
  k = k_values,
  mean_silhouette = map_dbl(fits, \(f) mean(cluster::silhouette(f$cluster, dist(x))[, "sil_width"])),
  within_ss_share = map_dbl(fits, \(f) f$tot.withinss / f$totss)
)
best <- which.max(k_selection$mean_silhouette)
k_selection <- k_selection |> mutate(chosen = row_number() == best)
fit <- fits[[best]]

# Number the groups from the highest to the lowest average score.
order_map <- tibble(raw = seq_len(nrow(fit$centers)),
                    avg = rowMeans(fit$centers)) |>
  arrange(desc(avg)) |>
  mutate(cluster = row_number())

country_clusters <- latest_wide |>
  select(iso3c, country) |>
  left_join(tibble(iso3c = rownames(x), raw = unname(fit$cluster)), by = "iso3c") |>
  left_join(select(order_map, raw, cluster), by = "raw") |>
  mutate(
    missing_share = miss_share,
    note = if_else(is.na(cluster),
                   str_glue("Left out: no latest value for {round(100 * missing_share)}% of the clustering indicators."),
                   NA_character_)
  ) |>
  select(iso3c, country, cluster, note) |>
  arrange(cluster, country)

cluster_profiles <- as_tibble(x, rownames = "iso3c") |>
  pivot_longer(-iso3c, names_to = "indicator_code", values_to = "z_score") |>
  left_join(select(country_clusters, iso3c, cluster), by = "iso3c") |>
  left_join(latest_only |> select(iso3c, indicator_code, indicator_name, latest_value),
            by = c("iso3c", "indicator_code")) |>
  summarise(n_countries = n(),
            mean_z_score = mean(z_score),       # above 0 = better than average
            mean_latest_value = mean(latest_value),
            .by = c(cluster, indicator_code, indicator_name)) |>
  arrange(cluster, indicator_code)

write_csv(country_clusters, file.path(out_dir, "country_clusters.csv"), na = "")
write_csv(cluster_profiles, file.path(out_dir, "cluster_profiles.csv"), na = "")
write_csv(k_selection, file.path(out_dir, "cluster_k_selection.csv"), na = "")

# ---- chart of the groups --------------------------------------------------
# Pick a side for each point's label, so that labels cover as few points and
# other labels as possible. Works in approximate pixels for a plot area of
# the given size. Returns "right", "left", "top" or "bottom" for each point.
place_labels <- function(x, y, label, width_px = 650, height_px = 400,
                         char_px = 6.2, line_px = 12, gap_px = 7) {
  px <- (x - min(x)) / diff(range(x)) * width_px
  py <- (y - min(y)) / diff(range(y)) * height_px
  w <- nchar(label) * char_px
  h <- line_px
  sides <- c("right", "left", "top", "bottom")
  box <- \(i, s) switch(s,
    right  = c(px[i] + gap_px, px[i] + gap_px + w[i], py[i] - h / 2, py[i] + h / 2),
    left   = c(px[i] - gap_px - w[i], px[i] - gap_px, py[i] - h / 2, py[i] + h / 2),
    top    = c(px[i] - w[i] / 2, px[i] + w[i] / 2, py[i] + gap_px, py[i] + gap_px + h),
    bottom = c(px[i] - w[i] / 2, px[i] + w[i] / 2, py[i] - gap_px - h, py[i] - gap_px))
  overlap <- \(a, b) max(0, min(a[2], b[2]) - max(a[1], b[1])) *
    max(0, min(a[4], b[4]) - max(a[3], b[3]))
  out <- character(length(x))
  placed <- list()
  # Place the labels of the most crowded points first.
  crowd <- map_dbl(seq_along(x), \(i) sum(sqrt((px - px[i])^2 + (py - py[i])^2) < 60))
  for (i in order(-crowd)) {
    cost <- map_dbl(sides, \(s) {
      b <- box(i, s)
      on_points <- sum(map_dbl(seq_along(x)[-i], \(j) overlap(b, c(px[j] - 6, px[j] + 6, py[j] - 6, py[j] + 6))))
      on_labels <- sum(map_dbl(placed, \(q) overlap(b, q)))
      off_plot <- (max(0, b[2] - width_px) + max(0, -b[1])) * h
      on_points + on_labels + off_plot
    })
    out[i] <- sides[which.min(cost)]
    placed <- c(placed, list(box(i, out[i])))
  }
  out
}

# Each grouped country's latest value on the two indicators set in
# config.yml (chart_x and chart_y).
ind_x <- d$indicators |> filter(indicator_code == ccfg$chart_x)
ind_y <- d$indicators |> filter(indicator_code == ccfg$chart_y)
latest_of <- \(code) d$latest |>
  filter(indicator_code == code) |>
  select(iso3c, value = latest_value)
pts <- country_clusters |>
  filter(!is.na(cluster)) |>
  select(iso3c, country, cluster) |>
  left_join(rename(latest_of(ccfg$chart_x), x = value), by = "iso3c") |>
  left_join(rename(latest_of(ccfg$chart_y), y = value), by = "iso3c") |>
  mutate(n = n(), .by = cluster) |>
  mutate(group = factor(str_glue("Group {cluster} ({n} countries)")),
         side = place_labels(x, y, country))
# Regional medians use every country with a latest value, Kosovo included.
median_x <- median(latest_of(ccfg$chart_x)$value, na.rm = TRUE)
median_y <- median(latest_of(ccfg$chart_y)$value, na.rm = TRUE)
k_chosen <- k_selection |> filter(chosen)
left_out <- country_clusters |> filter(is.na(cluster)) |> pull(country)

dx <- diff(range(pts$x)) * 0.012
dy <- diff(range(pts$y)) * 0.02
pts <- pts |>
  mutate(lx = x + case_when(side == "right" ~ dx, side == "left" ~ -dx, .default = 0),
         ly = y + case_when(side == "top" ~ dy, side == "bottom" ~ -dy, .default = 0),
         hjust = case_when(side == "right" ~ 0, side == "left" ~ 1, .default = 0.5),
         vjust = case_when(side == "top" ~ 0, side == "bottom" ~ 1, .default = 0.5))

group_colors <- unname(okabe[c("blue", "vermillion", "green", "purple", "orange", "sky")])
group_shapes <- c(16, 17, 15, 18, 3, 4)

p <- ggplot(pts, aes(x, y)) +
  geom_vline(xintercept = median_x, linetype = "dashed", colour = "grey60") +
  geom_hline(yintercept = median_y, linetype = "dashed", colour = "grey60") +
  annotate("text", x = median_x, y = min(pts$y), label = " Regional median",
           hjust = 0, vjust = 0, size = 3, colour = "grey40") +
  annotate("text", x = max(pts$x), y = median_y, label = "Regional median",
           hjust = 1, vjust = -0.5, size = 3, colour = "grey40") +
  geom_point(aes(colour = group, shape = group), size = 3.2) +
  geom_text(aes(lx, ly, label = country, hjust = hjust, vjust = vjust),
            size = 3, colour = "grey20") +
  scale_colour_manual(values = group_colors, name = NULL) +
  scale_shape_manual(values = group_shapes, name = NULL) +
  scale_x_continuous(expand = expansion(mult = 0.12)) +
  labs(
    title = str_glue("Exploratory: {k_chosen$k} groups of countries by their latest values"),
    subtitle = str_glue("The groups come from {length(cl_used)} indicators. These two separate the groups most clearly."),
    x = str_glue("{ind_x$name} ({ind_x$unit})"),
    y = str_glue("{ind_y$name} ({ind_y$unit})"),
    caption = str_wrap(str_glue(
      "{d$source_text} Latest year for each country. Groups from k-means, mean silhouette width ",
      "{round(k_chosen$mean_silhouette, 2)}, so the groups are only weakly separated. ",
      "Not used in the dashboard. See scripts/eda/clusters.R for the reasons.",
      if (length(left_out) > 0) " Left out for missing data: {str_flatten_comma(left_out)}." else ""), 140)
  ) +
  theme_tracker(11)
save_figure(p, "cluster_groups", width = 9, height = 6, dir = out_dir)

# ---- report ----------------------------------------------------------------
cat("\n== Clusters (exploratory) ==\n")
cat("Indicators used:", str_flatten_comma(cl_used), "\n")
cat("Indicators left out for gaps:", str_flatten_comma(setdiff(cl_ind, cl_used)), "\n")
print(k_selection)
country_clusters |>
  summarise(countries = str_flatten_comma(country), .by = cluster) |>
  print(width = Inf)
