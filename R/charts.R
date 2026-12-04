# Shared data loading, colors and static charts.
#
# Used by scripts/04-figures.R (static PDF and PNG files) and by dashboard.qmd
# (through R/widgets.R). Reads only data/processed/ and outputs/tables/.

suppressPackageStartupMessages({
  library(tidyverse)
})

cfg <- yaml::read_yaml(here::here("config.yml"))

# ---- colors and labels ---------------------------------------------------
# Okabe-Ito colors, which colorblind readers can tell apart.
okabe <- c(blue = "#0072B2", orange = "#E69F00", vermillion = "#D55E00",
           green = "#009E73", sky = "#56B4E9", purple = "#CC79A7",
           grey = "#999999", black = "#000000")

status_levels <- c("Target met", "Target met, moving away", "On track", "Improving too slowly", "Off track",
                   "Too few years for a trend", "No data")
status_colors <- c("Target met" = okabe[["green"]], "Target met, moving away" = okabe[["purple"]],
                   "On track" = okabe[["sky"]],
                   "Improving too slowly" = okabe[["orange"]],
                   "Off track" = okabe[["vermillion"]],
                   "Too few years for a trend" = "#BBBBBB", "No data" = "#BBBBBB")
# Shapes pair with colors so the status reads in grayscale too.
status_shapes <- c("Target met" = 16, "Target met, moving away" = 15, "On track" = 17, "Improving too slowly" = 18,
                   "Off track" = 4, "Too few years for a trend" = 1, "No data" = 0)

covid_years <- as.integer(unlist(cfg$analysis$covid_years))
version_levels <- c(str_glue("Without {str_flatten(covid_years, ' and ')}"), "All years")
default_version <- version_levels[1]
version_colors <- set_names(c(okabe[["blue"]], okabe[["orange"]]), version_levels)
version_linetypes <- set_names(c("dashed", "dotted"), version_levels)


theme_tracker <- function(base_size = 12) {
  theme_minimal(base_size = base_size) +
    theme(
      plot.title.position = "plot",
      plot.caption.position = "plot",
      plot.title = element_text(face = "bold"),
      plot.caption = element_text(hjust = 0, colour = "grey30", size = rel(0.75)),
      panel.grid.minor = element_blank(),
      plot.background = element_rect(fill = "white", colour = NA),
      legend.position = "bottom"
    )
}

# ---- helpers -------------------------------------------------------------
# Same definition as in scripts/03-analysis.R: higher always means better.
goodness <- function(value, better, target) {
  case_when(
    better == "higher" ~ value,
    better == "lower"  ~ -value,
    better == "target" ~ -abs(value - target)
  )
}

# A ratio near the edge of its target range, e.g., 1.031 against 1.03, needs
# one more decimal. Projections use precise = TRUE for that reason.
fmt_value <- function(x, unit, precise = FALSE) {
  acc <- if_else(unit == "ratio", if (precise) 0.001 else 0.01, 0.1)
  map2_chr(x, acc, \(v, a) if (is.na(v)) NA_character_ else scales::number(v, accuracy = a))
}

# The 2030 target in words, e.g., "70 or lower, per 100K live births".
# NA for an indicator without a target.
target_text <- function(target, better, unit, band_low = NA, band_high = NA) {
  num <- \(x) if_else(unit == "%", str_glue("{x}%"), as.character(x))
  per <- if_else(unit %in% c("%", "ratio"), "", str_glue(", {unit}"))
  case_when(
    is.na(target)                      ~ NA_character_,
    !is.na(band_low)                   ~ str_glue("from {band_low} to {band_high}"),
    better == "higher"                 ~ str_glue("{num(target)} or higher{per}"),
    better == "lower"                  ~ str_glue("{num(target)} or lower{per}"),
    TRUE                               ~ str_glue("{num(target)}{per}")
  )
}

# Three year labels for a time axis, e.g., 2010, 2017 and 2024. The years
# come from config.yml, so the labels follow a change of period.
year_breaks <- function(from, to) round(seq(from, to, length.out = 3))

# Notes on the rules from config.yml for chart captions, e.g., "Primary
# completion rate is capped at 100." and "Gender parity index (primary
# enrollment) from 0.97 to 1.03 counts as best."
rules_note <- function(d, band_means = "counts as best", cap_for = "") {
  caps <- d$indicators |> filter(!is.na(cap)) |>
    mutate(t = str_glue("{name} is capped at {cap}{cap_for}."))
  bands <- d$indicators |> filter(!is.na(band_low)) |>
    mutate(t = str_glue("{name} from {band_low} to {band_high} {band_means}."))
  str_flatten(c(caps$t, bands$t), " ")
}

# ---- load everything once --------------------------------------------------
load_tracker_data <- function() {
  proc <- here::here(cfg$paths$processed)
  tabs <- here::here(cfg$paths$outputs, "tables")
  rd <- \(dir, f) read_csv(file.path(dir, f), show_col_types = FALSE)

  indicators <- map(cfg$indicators, \(x) tibble(
    indicator_code = x$code,
    name           = x$name,
    short          = x$short_name,
    sdg            = as.integer(x$sdg),
    unit           = x$unit,
    target         = x$target_2030 %||% NA_real_,
    better         = x$better,
    band_low       = x$target_band[1] %||% NA_real_,
    band_high      = x$target_band[2] %||% NA_real_,
    cap            = x$cap_for_target %||% NA_real_,
    analyze_trend  = x$analyze_trend %||% TRUE
  )) |>
    list_rbind() |>
    mutate(short = fct_inorder(short),
           axis_label = str_glue("{short} ({unit})"))

  clean <- rd(proc, "eca_sdg_clean.csv") |>
    mutate(year = as.integer(year))
  access_date <- max(clean$access_date, na.rm = TRUE)

  analysis <- rd(proc, "eca_sdg_analysis.csv") |>
    mutate(trend_version = factor(trend_version, levels = version_levels))
  stopifnot(!anyNA(analysis$trend_version))

  countries <- clean |> distinct(iso3c, country) |> arrange(country)

  # Position of each latest value in the region: 0 = worst, 1 = best.
  # The cap applies, as in the target check. For an
  # indicator with a target range, e.g., gender parity from 0.97 to 1.03,
  # every value inside the range counts as best, so that differences of
  # 0.01 inside the range do not show as gaps.
  latest <- analysis |>
    filter(trend_version == "All years") |>
    select(iso3c, country, indicator_code, latest_year, latest_value) |>
    left_join(select(indicators, indicator_code, short, unit, better, target,
                     band_low, band_high, cap),
              by = "indicator_code") |>
    mutate(
      value_capped = if_else(is.na(cap), latest_value, pmin(latest_value, cap)),
      score = if_else(
        better == "target" & !is.na(band_low),
        -pmax(band_low - value_capped, value_capped - band_high, 0),
        goodness(value_capped, better, target)
      )
    ) |>
    mutate(
      range = max(score, na.rm = TRUE) - min(score, na.rm = TRUE),
      # If every country ties, e.g., all inside the parity range, all are best.
      position = if_else(range == 0, 1, (score - min(score, na.rm = TRUE)) / range),
      position = if_else(is.na(score), NA_real_, position),
      .by = indicator_code
    ) |>
    select(-range) |>
    mutate(label = fmt_value(latest_value, unit))

  list(
    cfg = cfg,
    indicators = indicators,
    countries = countries,
    clean = clean,
    analysis = analysis,
    latest = latest,
    regional_summary = rd(proc, "regional_summary.csv"),
    disparity = rd(proc, "regional_disparity.csv"),
    missingness = rd(proc, "missingness_summary.csv"),
    risk_flags = rd(tabs, "risk_flags.csv") |>
      mutate(trend_version = factor(trend_version, levels = version_levels)),
    access_date = access_date,
    source_text = str_glue("Source: World Bank WDI, accessed {access_date}.")
  )
}

# Regional median by year, from the countries with a value in that year.
regional_median_by_year <- function(d) {
  d$clean |>
    filter(!is.na(value)) |>
    summarise(median = median(value), n = n(), .by = c(indicator_code, year)) |>
    arrange(indicator_code, year)
}

# Fitted projection segment from the last trend year to the projection year.
projection_segments <- function(d) {
  py <- d$cfg$analysis$projection_year
  d$analysis |>
    filter(!is.na(slope)) |>
    transmute(iso3c, country, indicator_code, trend_version,
              x = trend_last_year, xend = py,
              y = trend_last_value, yend = projected_2030)
}

# ---- static charts --------------------------------------------------------
fig_position_heatmap <- function(d) {
  p_data <- d$latest |>
    mutate(country = fct_rev(factor(country, levels = d$countries$country)),
           label = replace_na(label, "No data"),
           text_col = if_else(!is.na(position) & position < 0.45, "white", "black"))

  ggplot(p_data, aes(short, country)) +
    geom_tile(aes(fill = position), colour = "white", linewidth = 0.6) +
    geom_text(aes(label = label, colour = text_col), size = 3) +
    scale_fill_viridis_c(limits = c(0, 1), breaks = c(0, 0.5, 1),
                         labels = c("Worst in region", "Middle", "Best in region"),
                         na.value = "grey92", name = NULL) +
    scale_colour_identity() +
    scale_x_discrete(position = "top", labels = \(x) str_wrap(x, 12)) +
    labs(
      title = "Where each country stands on its latest value",
      subtitle = "Color shows the position between the worst and the best latest value in the region.\nNumbers are the latest values. Grey cells have no data.",
      x = NULL, y = NULL,
      caption = str_glue("{d$source_text} The latest year differs by country and indicator.\n",
                         rules_note(d, cap_for = " for the color"))
    ) +
    theme_tracker(11) +
    theme(panel.grid = element_blank(), legend.key.width = unit(2.5, "cm"))
}

fig_status <- function(d) {
  ind <- d$indicators |> filter(!is.na(target))
  p_data <- d$analysis |>
    filter(indicator_code %in% ind$indicator_code) |>
    left_join(select(d$indicators, indicator_code, short), by = "indicator_code") |>
    mutate(status = factor(status, levels = status_levels),
           country = fct_rev(factor(country, levels = d$countries$country)))

  ggplot(p_data, aes(short, country, colour = status, shape = status)) +
    geom_point(size = 3.2, stroke = 1.1) +
    facet_wrap(~trend_version) +
    scale_colour_manual(values = status_colors, drop = FALSE, name = NULL) +
    scale_shape_manual(values = status_shapes, drop = FALSE, name = NULL) +
    scale_x_discrete(labels = \(x) str_wrap(x, 12)) +
    labs(
      title = "Progress toward the 2030 targets",
      subtitle = paste0("Target met, moving away: the latest value meets the target, but the straight line does not in 2030.\n",
                        "On track: the straight line trend reaches the target by 2030.\n",
                        "Improving too slowly: improving, but the line misses the target. Off track: not improving."),
      x = NULL, y = NULL,
      caption = str_glue("{d$source_text} {rules_note(d, band_means = 'counts as met')}")
    ) +
    theme_tracker(11) +
    theme(axis.text.x = element_text(size = 8)) +
    guides(colour = guide_legend(nrow = 2), shape = guide_legend(nrow = 2))
}

fig_trend <- function(d, code) {
  ind <- d$indicators |> filter(indicator_code == code)
  # Country as a factor with every country, so that a country without data
  # still gets an empty panel, e.g., Azerbaijan for the Gini index.
  as_country <- \(x) factor(x, levels = d$countries$country)
  obs <- d$clean |> filter(indicator_code == code, !is.na(value)) |>
    mutate(country = as_country(country))
  seg <- projection_segments(d) |> filter(indicator_code == code) |>
    mutate(country = as_country(country))
  flags <- d$risk_flags |>
    filter(indicator_code == code, trend_version == default_version) |>
    summarise(flag = str_flatten_comma(flag), .by = country)
  strip <- d$countries |>
    left_join(flags, by = "country") |>
    mutate(strip = if_else(is.na(flag), country, str_glue("{country}\n{flag}")))
  relabel <- \(x) set_names(strip$strip, strip$country)[x]

  p <- ggplot() +
    annotate("rect", xmin = min(covid_years) - 0.5, xmax = max(covid_years) + 0.5,
             ymin = -Inf, ymax = Inf, fill = "grey92")

  if (!is.na(ind$band_low)) {
    p <- p + annotate("rect", xmin = -Inf, xmax = Inf, ymin = ind$band_low,
                      ymax = ind$band_high, fill = okabe[["green"]], alpha = 0.15)
  }
  if (!is.na(ind$target) && is.na(ind$band_low)) {
    # Values on this side of the target meet it.
    p <- p + annotate("rect", xmin = -Inf, xmax = Inf,
                      ymin = if (ind$better == "higher") ind$target else -Inf,
                      ymax = if (ind$better == "higher") Inf else ind$target,
                      fill = okabe[["green"]], alpha = 0.1)
  }
  if (!is.na(ind$target)) {
    p <- p + geom_hline(yintercept = ind$target, colour = okabe[["green"]], linewidth = 0.5)
  }
  if (!ind$analyze_trend) {
    p <- p + geom_hline(yintercept = 0, colour = "grey50", linewidth = 0.3)
  }

  subtitle <- if (ind$analyze_trend) {
    str_glue("Black: reported values. Colored lines: linear projection to {d$cfg$analysis$projection_year} from the last value, recent years weighted more, ",
             "fitted without {str_flatten(covid_years, ' and ')} (blue, dashed) and on all years (orange, dotted).",
             if (!is.na(ind$target)) "\nGreen line: 2030 target of {ind$target}. Green area: values that meet the target." else "")
  } else {
    "Black: reported values. A growth rate already measures change, so there is no trend or projection."
  }

  if (nrow(seg) > 0) {
    p <- p +
      geom_segment(data = seg, aes(x = x, xend = xend, y = y, yend = yend,
                                   colour = trend_version, linetype = trend_version),
                   linewidth = 0.6) +
      scale_colour_manual(values = version_colors, name = NULL, drop = FALSE) +
      scale_linetype_manual(values = version_linetypes, name = NULL, drop = FALSE)
  }

  p +
    geom_line(data = obs, aes(year, value), linewidth = 0.5) +
    geom_point(data = obs, aes(year, value), size = 0.7) +
    facet_wrap(~country, ncol = 6, labeller = as_labeller(relabel), drop = FALSE) +
    scale_x_continuous(breaks = year_breaks(d$cfg$period$start_year, d$cfg$analysis$projection_year),
                       limits = c(d$cfg$period$start_year, d$cfg$analysis$projection_year)) +
    labs(
      title = str_glue("{ind$name}, {d$cfg$period$start_year} to {max(obs$year)}"),
      subtitle = str_wrap(subtitle, 120),
      x = NULL, y = ind$unit,
      caption = str_glue("{d$source_text} Grey band: {str_flatten(covid_years, ' and ')}. ",
                         "Panel labels name the risk flags from the trend without {str_flatten(covid_years, ' and ')}.\n",
                         "A straight line projection assumes the past trend continues. It is not a forecast.")
    ) +
    theme_tracker(10) +
    theme(strip.text = element_text(size = 8, hjust = 0),
          axis.text.x = element_text(size = 7),
          panel.spacing.x = unit(1.4, "lines"))
}

fig_profile <- function(d, iso) {
  cname <- d$countries$country[d$countries$iso3c == iso]
  med <- regional_median_by_year(d) |>
    left_join(select(d$indicators, indicator_code, axis_label), by = "indicator_code")
  obs <- d$clean |>
    filter(iso3c == iso, !is.na(value)) |>
    left_join(select(d$indicators, indicator_code, axis_label), by = "indicator_code")
  lab_levels <- d$indicators$axis_label

  p1 <- ggplot() +
    geom_line(data = med, aes(year, median, linetype = "Regional median"), colour = "grey45") +
    geom_line(data = obs, aes(year, value, linetype = cname), colour = okabe[["blue"]], linewidth = 0.8) +
    geom_point(data = obs, aes(year, value), colour = okabe[["blue"]], size = 1) +
    facet_wrap(~factor(axis_label, levels = lab_levels), ncol = 5, scales = "free_y",
               labeller = label_wrap_gen(24), drop = FALSE) +
    scale_linetype_manual(values = set_names(c("solid", "dashed"), c(cname, "Regional median")),
                          name = NULL) +
    scale_x_continuous(breaks = year_breaks(d$cfg$period$start_year, d$cfg$period$end_year)) +
    labs(x = NULL, y = NULL) +
    theme_tracker(9) +
    theme(strip.text = element_text(size = 7.5, hjust = 0),
          panel.spacing.x = unit(1.2, "lines"))

  pos <- d$latest |>
    mutate(short = factor(short, levels = rev(levels(d$indicators$short))))
  avg <- pos |> summarise(position = mean(position, na.rm = TRUE), .by = short)
  this <- pos |> filter(iso3c == iso)

  p2 <- ggplot(mapping = aes(position, short)) +
    geom_point(data = avg, aes(shape = "Regional average", colour = "Regional average"), size = 3) +
    geom_point(data = filter(this, !is.na(position)), aes(shape = cname, colour = cname), size = 3) +
    geom_text(data = filter(this, is.na(position)), aes(x = 0.5, label = "No data"),
              colour = "grey40", size = 3) +
    scale_shape_manual(values = set_names(c(16, 18), c(cname, "Regional average")), name = NULL) +
    scale_colour_manual(values = set_names(c(okabe[["blue"]], "grey45"), c(cname, "Regional average")),
                        name = NULL) +
    scale_x_continuous(limits = c(0, 1), breaks = c(0, 0.5, 1),
                       labels = c("Worst in region", "", "Best in region")) +
    labs(x = "Position of the latest value in the region", y = NULL) +
    theme_tracker(10)

  patchwork::wrap_plots(p1, p2, ncol = 1, heights = c(2, 1.4)) +
    patchwork::plot_annotation(
      title = str_glue("Country profile: {cname}"),
      subtitle = "Top: reported values and the regional median for each year. Bottom: where the latest value stands in the region.",
      caption = str_glue("{d$source_text} The regional median uses the countries with a value in each year.\n",
                         rules_note(d, cap_for = " for the position")),
      theme = theme_tracker(11)
    )
}

# ---- saving ---------------------------------------------------------------
# cairo_pdf embeds fonts, but on macOS it needs XQuartz. Without it, fall back
# to the standard pdf() device, which uses Helvetica, one of the 14 fonts every
# PDF reader has. If Ghostscript is installed, embed the fonts afterwards.
cairo_pdf_works <- local({
  ok <- NULL
  function() {
    if (is.null(ok)) {
      ok <<- tryCatch({
        f <- tempfile(fileext = ".pdf")
        grDevices::cairo_pdf(f)
        grDevices::dev.off()
        file.exists(f) && file.size(f) > 0
      }, warning = \(w) FALSE, error = \(e) FALSE)
    }
    ok
  }
})

save_figure <- function(plot, name, width, height,
                        dir = here::here(cfg$paths$outputs, "figures")) {
  dir.create(dir, showWarnings = FALSE, recursive = TRUE)
  pdf_file <- file.path(dir, paste0(name, ".pdf"))
  if (cairo_pdf_works()) {
    ggsave(pdf_file, plot, width = width, height = height, device = cairo_pdf, bg = "white")
  } else {
    ggsave(pdf_file, plot, width = width, height = height, device = grDevices::pdf,
           useDingbats = FALSE, bg = "white")
    if (nzchar(Sys.which("gs"))) grDevices::embedFonts(pdf_file)
  }
  ggsave(file.path(dir, paste0(name, ".png")), plot, width = width, height = height,
         device = ragg::agg_png, dpi = 300, bg = "white")
  invisible(file.path(dir, name))
}
