# 01-fetch-data.R
#
# Download the WDI indicators in config.yml for the countries and years in
# config.yml, and save them to data/raw/ with today's date in the file name.
#
#   Rscript scripts/01-fetch-data.R            # use today's file if it exists
#   Rscript scripts/01-fetch-data.R --refresh  # download again
#
# Output: data/raw/wdi_eca_sdg_YYYY-MM-DD.csv, long format, one row per
# indicator x country x year as returned by the World Bank API. Values the API
# does not return stay absent. This script does not fill in or change values.

suppressPackageStartupMessages({
  library(tidyverse)
})

cfg <- yaml::read_yaml(here::here("config.yml"))
refresh <- "--refresh" %in% commandArgs(trailingOnly = TRUE)

access_date <- Sys.Date()
raw_dir <- here::here(cfg$paths$raw)
out_file <- file.path(raw_dir, str_glue("wdi_eca_sdg_{access_date}.csv"))
dir.create(raw_dir, showWarnings = FALSE, recursive = TRUE)

# ---- countries ---------------------------------------------------------
# countrycode has no ISO3 code for Kosovo. The World Bank uses XKX.
countries <- tibble(country_config = unlist(cfg$region$countries)) |>
  mutate(iso3c = countrycode::countrycode(
    country_config, "country.name", "iso3c",
    custom_match = c(Kosovo = "XKX")
  ))

if (anyNA(countries$iso3c)) {
  stop("No ISO3 code for: ",
       str_flatten_comma(countries$country_config[is.na(countries$iso3c)]),
       call. = FALSE)
}
if (anyDuplicated(countries$iso3c)) {
  stop("Two config countries map to the same ISO3 code.", call. = FALSE)
}

# ---- indicators --------------------------------------------------------
indicators <- map(cfg$indicators, \(x) tibble(code = x$code, name = x$name)) |>
  list_rbind()

# ---- download ----------------------------------------------------------
# One API call per indicator, so one failure does not stop the rest.
# Each call is tried up to 3 times before it is recorded as failed.
fetch_one <- function(code, tries = 3) {
  for (i in seq_len(tries)) {
    res <- tryCatch(
      wbstats::wb_data(
        indicator   = code,
        country     = countries$iso3c,
        start_date  = cfg$period$start_year,
        end_date    = cfg$period$end_year,
        return_wide = FALSE
      ),
      error = \(e) e
    )
    if (!inherits(res, "error")) return(as_tibble(res))
    message("  ", code, " attempt ", i, " failed: ", conditionMessage(res))
    if (i < tries) Sys.sleep(2^i)
  }
  NULL
}

if (file.exists(out_file) && !refresh) {
  message("Using the file already saved today: ", out_file)
  message("Run with --refresh to download again.")
  wdi <- read_csv(out_file, show_col_types = FALSE)
  # A saved file holds every indicator, because a partial download is not
  # saved. Still check, e.g., in case an indicator was added to config.yml
  # after the file was saved.
  failed <- setdiff(indicators$code, unique(wdi$indicator_id))
} else {
  message("Downloading ", nrow(indicators), " indicators for ",
          nrow(countries), " countries, ",
          cfg$period$start_year, " to ", cfg$period$end_year, ".")
  results <- set_names(indicators$code) |> map(fetch_one)
  failed <- names(keep(results, is.null))
  wdi <- list_rbind(compact(results))

  if (nrow(wdi) == 0) {
    stop("The API returned no data. Is the World Bank API down? ",
         "No file was written.", call. = FALSE)
  }
  # Do not save a partial download. A saved file is reused for the rest of
  # the day, so a partial file would hide the failure from the next run and
  # from script 02.
  if (length(failed) > 0) {
    stop("These indicators failed to download: ", str_flatten_comma(failed),
         ". No file was written. Run the script again.", call. = FALSE)
  }

  wdi <- wdi |>
    rename(year = date) |>
    mutate(access_date = access_date) |>
    arrange(indicator_id, iso3c, year)

  write_csv(wdi, out_file, na = "")
  message("Saved ", nrow(wdi), " rows to ", out_file)
}

# ---- summary -----------------------------------------------------------
# Count only rows with a value. The API may also return rows with no value.
has_value <- wdi |> filter(!is.na(value))

cat("\n== Rows with a value, by indicator ==\n")
indicators |>
  left_join(
    has_value |>
      summarise(rows = n(), countries = n_distinct(iso3c),
                first_year = min(year), last_year = max(year),
                .by = indicator_id),
    by = c(code = "indicator_id")
  ) |>
  mutate(rows = replace_na(rows, 0L), countries = replace_na(countries, 0L)) |>
  print(n = Inf, width = Inf)

cat("\n== Countries with no value at all for an indicator ==\n")
no_data <- expand_grid(code = indicators$code, iso3c = countries$iso3c) |>
  anti_join(distinct(has_value, indicator_id, iso3c),
            by = c(code = "indicator_id", "iso3c")) |>
  left_join(countries, by = "iso3c")
if (nrow(no_data) == 0) {
  cat("None.\n")
} else {
  no_data |>
    summarise(countries = str_flatten_comma(country_config), .by = code) |>
    print(n = Inf, width = Inf)
}

cat("\n== Countries missing from the download ==\n")
missing_countries <- setdiff(countries$iso3c, unique(wdi$iso3c))
cat(if (length(missing_countries) == 0) "None." else
  str_flatten_comma(missing_countries), "\n")

cat("\n== Indicators that failed to download ==\n")
cat(if (length(failed) == 0) "None." else str_flatten_comma(failed), "\n")

if (length(failed) > 0) {
  stop("The saved file has no rows for: ", str_flatten_comma(failed),
       ". Run again with --refresh.", call. = FALSE)
}
