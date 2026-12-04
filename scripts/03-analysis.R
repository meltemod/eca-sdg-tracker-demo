# 03-analysis.R
#
# Compute three analysis layers from the clean table:
#   1. Status: the latest value per country and indicator, the regional
#      summary, and progress toward the 2030 target.
#   2. Trend: a straight line fitted to each country's series, and whether
#      progress sped up or slowed down in recent years.
#   3. Risk: a straight line projection to 2030, risk flags for series that
#      will miss the target, and whether the gap between countries grew.
#
# The plan's fourth layer, groups of countries from k-means, is in
# scripts/eda/clusters.R. That script explains why it is not part of the
# analysis.
#
#   Rscript scripts/03-analysis.R
#
# All rules and thresholds are in config.yml under indicators and analysis.
#
# Outputs:
#   data/processed/eca_sdg_analysis.csv     one row per country x indicator x
#                                           trend version (all years, or
#                                           without the COVID years)
#   data/processed/regional_summary.csv     one row per indicator
#   data/processed/regional_disparity.csv   one row per indicator
#   outputs/tables/risk_flags.csv           one row per flag

suppressPackageStartupMessages({
  library(tidyverse)
})

cfg <- yaml::read_yaml(here::here("config.yml"))
acfg <- cfg$analysis
proc_dir <- here::here(cfg$paths$processed)
tab_dir <- here::here(cfg$paths$outputs, "tables")
dir.create(tab_dir, showWarnings = FALSE, recursive = TRUE)

clean <- read_csv(file.path(proc_dir, "eca_sdg_clean.csv"),
                  show_col_types = FALSE) |>
  mutate(year = as.integer(year))

# ---- indicator rules from config.yml -----------------------------------
rules <- map(cfg$indicators, \(x) tibble(
  indicator_code = x$code,
  better         = x$better,
  target         = x$target_2030 %||% NA_real_,
  band_low       = x$target_band[1] %||% NA_real_,
  band_high      = x$target_band[2] %||% NA_real_,
  cap            = x$cap_for_target %||% NA_real_,
  analyze_trend  = x$analyze_trend %||% TRUE
)) |> list_rbind()
stopifnot(all(rules$better %in% c("higher", "lower", "target")))

# ---- helpers -----------------------------------------------------------
# "Goodness" turns a value into a score where higher always means better.
# For "target" indicators, the score is minus the distance from the target.
goodness <- function(value, better, target) {
  case_when(
    better == "higher" ~ value,
    better == "lower"  ~ -value,
    better == "target" ~ -abs(value - target)
  )
}

# Does a value meet the target? The cap applies here.
meets_target <- function(value, better, target, band_low, band_high, cap) {
  v <- if_else(is.na(cap), value, pmin(value, cap))
  case_when(
    is.na(target) | is.na(v)              ~ NA,
    better == "higher"                    ~ v >= target,
    better == "lower"                     ~ v <= target,
    better == "target" & !is.na(band_low) ~ v >= band_low & v <= band_high,
    better == "target"                    ~ v == target
  )
}

# How far a value is from meeting the target, in the indicator's unit.
gap_to_target <- function(value, better, target, band_low, band_high, cap) {
  v <- if_else(is.na(cap), value, pmin(value, cap))
  lo <- coalesce(band_low, target)
  hi <- coalesce(band_high, target)
  case_when(
    is.na(target) | is.na(v) ~ NA_real_,
    better == "higher"       ~ pmax(target - v, 0),
    better == "lower"        ~ pmax(v - target, 0),
    better == "target"       ~ pmax(lo - v, v - hi, 0)
  )
}

# Slope of a straight line fitted by least squares. NA if too few points.
# With `w`, a weighted least squares fit.
slope_of <- function(y, x, min_n, w = NULL) {
  ok <- !is.na(y)
  if (sum(ok) < min_n) return(NA_real_)
  unname(coef(lm(y[ok] ~ x[ok], weights = w[ok]))[2])
}
intercept_of <- function(y, x, min_n, w = NULL) {
  ok <- !is.na(y)
  if (sum(ok) < min_n) return(NA_real_)
  unname(coef(lm(y[ok] ~ x[ok], weights = w[ok]))[1])
}
# Weight of each year for the trend line: 1 for the last year with a value,
# halving for every `half_life` years before it.
recent_weights <- function(year, half_life) 0.5^((max(year) - year) / half_life)

# ---- layers 1 to 3: one row per country x indicator x trend version -----
obs <- clean |>
  filter(!is.na(value)) |>
  left_join(rules, by = "indicator_code") |>
  mutate(score = goodness(value, better, target))

min_n   <- acfg$min_points_trend
win     <- acfg$recent_window_years
covid   <- as.integer(unlist(acfg$covid_years))
half_life <- acfg$trend_half_life_years

# The latest value does not depend on the trend version. It always uses all
# years, so a value from 2020 or 2021 still counts as the latest value.
latest <- obs |>
  summarise(
    n_points     = n(),
    first_year   = min(year),
    latest_year  = max(year),
    latest_value = value[which.max(year)],
    .by = c(iso3c, indicator_code)
  )

# Trend checks, run on the years given. Called once with all years and once
# without the COVID years.
trend_checks <- function(d) {
  d |>
    group_by(iso3c, indicator_code) |>
    arrange(year, .by_group = TRUE) |>
    summarise(
      trend_points = n(),
      trend_last_year = max(year),
      # Long-run trend over the years with a value, with more weight on
      # recent years. The projection starts at the last value.
      trend_last_value = last(value),
      slope        = slope_of(value, year, min_n, recent_weights(year, half_life)),
      intercept    = intercept_of(value, year, min_n, recent_weights(year, half_life)),
      improvement_per_year = slope_of(score, year, min_n, recent_weights(year, half_life)),
      # Pace: trend in the last `win` years of data against the years before.
      rate_recent  = slope_of(score[year >  max(year) - win], year[year >  max(year) - win], 3),
      rate_early   = slope_of(score[year <= max(year) - win], year[year <= max(year) - win], 3),
      .groups = "drop"
    )
}

trends <- bind_rows(
  trend_checks(obs) |> mutate(trend_version = "All years"),
  trend_checks(filter(obs, !year %in% covid)) |>
    mutate(trend_version = str_glue("Without {str_flatten(covid, ' and ')}"))
)
versions <- unique(trends$trend_version)

analysis <- clean |>
  distinct(iso3c, country, indicator_code, indicator_name, sdg, unit) |>
  cross_join(tibble(trend_version = versions)) |>
  left_join(rules, by = "indicator_code") |>
  left_join(latest, by = c("iso3c", "indicator_code")) |>
  left_join(trends, by = c("iso3c", "indicator_code", "trend_version")) |>
  mutate(
    n_points = replace_na(n_points, 0L),
    trend_points = replace_na(trend_points, 0L),
    # No trend for indicators where config.yml turns it off.
    across(c(slope, intercept, improvement_per_year, rate_recent, rate_early),
           \(x) if_else(analyze_trend, x, NA_real_)),
    # Straight line from the last value, with the slope of the trend line.
    projected_2030 = trend_last_value + slope * (acfg$projection_year - trend_last_year),

    # Layer 1: status against the target.
    target_met_latest = meets_target(latest_value, better, target, band_low, band_high, cap),
    target_met_2030   = meets_target(projected_2030, better, target, band_low, band_high, cap),
    gap_latest        = gap_to_target(latest_value, better, target, band_low, band_high, cap),
    # Does the straight line reach the target by 2030? For a target range,
    # e.g., gender parity from 0.97 to 1.03, a line that moves fast toward 1
    # can cross the range and end on the other side. It still reaches the
    # target, so check whether the line enters the range, not only where it
    # ends.
    reaches_target_2030 = if_else(
      better == "target" & !is.na(band_low),
      pmin(trend_last_value, projected_2030) <= band_high &
        pmax(trend_last_value, projected_2030) >= band_low,
      target_met_2030),
    status = case_when(
      is.na(target)              ~ NA_character_,
      n_points == 0              ~ "No data",
      # The latest value meets the target, but the straight line does not
      # meet it in 2030. Not a risk flag, because the target is met now.
      target_met_latest & !is.na(target_met_2030) & !target_met_2030 ~ "Target met, moving away",
      target_met_latest          ~ "Target met",
      is.na(projected_2030)      ~ "Too few years for a trend",
      reaches_target_2030        ~ "On track",
      improvement_per_year > 0   ~ "Improving too slowly",
      TRUE                       ~ "Off track"
    ),

    # Layer 2: direction and pace.
    direction = case_when(
      is.na(improvement_per_year) ~ NA_character_,
      improvement_per_year > 0    ~ "Improving",
      improvement_per_year < 0    ~ "Worsening",
      TRUE                        ~ "No change"
    ),
    pace = case_when(
      is.na(rate_recent) | is.na(rate_early) ~ NA_character_,
      rate_recent > rate_early               ~ "Accelerating",
      rate_recent < rate_early               ~ "Decelerating",
      TRUE                                   ~ "Same pace"
    )
  ) |>
  select(iso3c, country, indicator_code, indicator_name, sdg, unit, better,
         target, trend_version, n_points, first_year, latest_year,
         latest_value, gap_latest, status, trend_points, slope, intercept,
         improvement_per_year, direction, rate_early, rate_recent, pace,
         projected_2030, trend_last_year, trend_last_value, band_low, band_high) |>
  arrange(sdg, indicator_code, country, trend_version)

stopifnot(nrow(analysis) ==
            n_distinct(clean$iso3c) * n_distinct(clean$indicator_code) * length(versions))

# Latest values, one row per country x indicator, for the layers that do not
# use a trend.
latest_only <- analysis |> filter(trend_version == versions[1])

# ---- regional summary of the latest values ------------------------------
regional_summary <- latest_only |>
  filter(n_points > 0) |>
  summarise(
    n_countries     = n(),
    mean            = mean(latest_value),
    median          = median(latest_value),
    min             = min(latest_value),
    country_min     = country[which.min(latest_value)],
    max             = max(latest_value),
    country_max     = country[which.max(latest_value)],
    latest_year_min = min(latest_year),
    latest_year_max = max(latest_year),
    .by = c(indicator_code, indicator_name, sdg, unit)
  )

# ---- disparity between countries -----------------------------------------
dw <- acfg$disparity_window_years
disparity <- obs |>
  filter(analyze_trend) |>
  mutate(ind_last = max(year), .by = indicator_code) |>
  summarise(
    start_value = first(value[year <= cfg$period$start_year + dw - 1]),
    end_value   = last(value[year > ind_last - dw]),
    .by = c(indicator_code, iso3c)
  ) |>
  filter(!is.na(start_value), !is.na(end_value)) |>
  summarise(
    n_countries = n(),
    sd_start    = sd(start_value),
    sd_end      = sd(end_value),
    .by = indicator_code
  ) |>
  mutate(sd_change_pct = 100 * (sd_end / sd_start - 1),
         gap_between_countries = case_when(sd_end > sd_start ~ "Widening",
                                           sd_end < sd_start ~ "Narrowing",
                                           TRUE ~ "No change")) |>
  left_join(distinct(clean, indicator_code, indicator_name), by = "indicator_code") |>
  relocate(indicator_name, .after = indicator_code)

# ---- risk flags ----------------------------------------------------------
risk_flags <- bind_rows(
  analysis |> filter(status == "Off track") |>
    mutate(flag = "Off track", detail = "Not improving and the 2030 target is not met."),
  analysis |> filter(status == "Improving too slowly") |>
    # A ratio needs 3 decimals near the edge of its range, e.g., 1.034
    # against 1.03. Add a decimal when the rounded value equals the target,
    # e.g., 99.96 against 100. A target range is named as a range.
    mutate(
      digits = if_else(unit == "ratio", 3L, 1L),
      digits = if_else(round(projected_2030, digits) == target, digits + 1L, digits),
      detail = str_glue(
        "Improving, but the straight line is at {sprintf('%.*f', digits, projected_2030)} ",
        "in {acfg$projection_year}, against a target of ",
        "{if_else(is.na(band_low), as.character(target), str_glue('{band_low} to {band_high}'))}."),
      flag = "Improving too slowly")
) |>
  select(trend_version, country, iso3c, indicator_name, indicator_code, sdg,
         flag, detail, latest_year, latest_value, target, status) |>
  arrange(trend_version, country, sdg, indicator_code, flag)

# ---- write ---------------------------------------------------------------
write_csv(analysis, file.path(proc_dir, "eca_sdg_analysis.csv"), na = "")
write_csv(regional_summary, file.path(proc_dir, "regional_summary.csv"), na = "")
write_csv(disparity, file.path(proc_dir, "regional_disparity.csv"), na = "")
write_csv(risk_flags, file.path(tab_dir, "risk_flags.csv"), na = "")

# ---- report --------------------------------------------------------------
cat("\n== Status for the 5 indicators with a target ==\n")
analysis |> filter(!is.na(target)) |>
  count(trend_version, indicator_name, status) |>
  pivot_wider(names_from = status, values_from = n, values_fill = 0) |>
  print(width = Inf)

cat("\n== Long-run direction ==\n")
analysis |> filter(!is.na(direction)) |> count(trend_version, indicator_name, direction) |>
  pivot_wider(names_from = direction, values_from = n, values_fill = 0) |>
  print(width = Inf)

cat("\n== Risk flags:", nrow(risk_flags), "==\n")
risk_flags |> count(trend_version, flag) |>
  pivot_wider(names_from = trend_version, values_from = n, values_fill = 0) |> print()

cat("\n== Gap between countries ==\n")
disparity |> mutate(across(where(is.double), \(v) round(v, 2))) |> print(width = Inf)
