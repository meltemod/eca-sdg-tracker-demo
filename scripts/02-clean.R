# 02-clean.R
#
# Read the newest WDI file in data/raw/, check it, add the indicator details
# and value notes from config.yml, and write a tidy table to data/processed/.
#
#   Rscript scripts/02-clean.R
#
# Outputs:
#   data/processed/eca_sdg_clean.csv
#     One row per country x indicator x year, for every combination in
#     config.yml. A missing value stays as an empty cell. Nothing is filled in.
#   data/processed/missingness_summary.csv
#     One row per country x indicator: how many years have a value, the first
#     and last year with a value, and the years without one.

suppressPackageStartupMessages({
  library(tidyverse)
})

cfg <- yaml::read_yaml(here::here("config.yml"))
years <- seq(cfg$period$start_year, cfg$period$end_year)

# ---- find the newest raw file ------------------------------------------
raw_files <- list.files(here::here(cfg$paths$raw),
                        pattern = "^wdi_eca_sdg_\\d{4}-\\d{2}-\\d{2}\\.csv$",
                        full.names = TRUE)
if (length(raw_files) == 0) {
  stop("No raw file found. Run scripts/01-fetch-data.R first.", call. = FALSE)
}
raw_file <- max(raw_files)   # ISO dates sort in time order
message("Reading ", basename(raw_file))

raw <- read_csv(
  raw_file,
  col_types = cols(
    indicator_id = col_character(), indicator = col_character(),
    iso2c = col_character(), iso3c = col_character(),
    country = col_character(), year = col_integer(), value = col_double(),
    unit = col_character(), obs_status = col_character(),
    last_updated = col_date(), access_date = col_date()
  )
)
n_raw <- nrow(raw)

# ---- lookup tables from config.yml -------------------------------------
# countrycode has no ISO3 code for Kosovo. The World Bank uses XKX.
countries <- tibble(country = unlist(cfg$region$countries)) |>
  mutate(iso3c = countrycode::countrycode(
    country, "country.name", "iso3c", custom_match = c(Kosovo = "XKX")
  ))
stopifnot(!anyNA(countries$iso3c), !anyDuplicated(countries$iso3c))

indicators <- map(cfg$indicators, \(x) tibble(
  indicator_code = x$code,
  indicator_name = x$name,
  sdg            = as.integer(x$sdg),
  unit           = x$unit,
  target_2030    = x$target_2030 %||% NA_real_
)) |> list_rbind()

value_notes <- map(cfg$value_notes %||% list(), \(x) tibble(
  iso3c = x$iso3c, indicator_code = x$indicator,
  year = as.integer(x$years), note = x$note
)) |> list_rbind()
if (nrow(value_notes) == 0) {
  value_notes <- tibble(iso3c = character(), indicator_code = character(),
                        year = integer(), note = character())
}

# ---- checks on the raw file --------------------------------------------
# The raw file should have exactly one row per indicator x country x year.
key <- c("indicator_code", "iso3c", "year")
raw <- raw |> rename(indicator_code = indicator_id)

dups <- raw |> count(across(all_of(key))) |> filter(n > 1)
if (nrow(dups) > 0) {
  print(dups)
  stop("The raw file has duplicate rows for the keys above.", call. = FALSE)
}

expected <- expand_grid(indicator_code = indicators$indicator_code,
                        iso3c = countries$iso3c, year = years)
not_in_raw <- anti_join(expected, raw, by = key)
not_expected <- anti_join(raw, expected, by = key)

# Country names: the API name should match the config name for every code.
name_check <- raw |>
  distinct(iso3c, api_name = country) |>
  full_join(countries, by = "iso3c")

# ---- build the clean table ---------------------------------------------
# Start from every expected combination, so that missing values show as
# empty cells rather than absent rows. Then add the raw values, the indicator
# details and the notes. Every join is on keys, and row counts are checked.
clean <- expected |>
  left_join(
    raw |> select(all_of(key), value, indicator_wdi_name = indicator,
                  last_updated, access_date),
    by = key
  ) |>
  left_join(countries, by = "iso3c") |>
  left_join(indicators, by = "indicator_code") |>
  left_join(value_notes, by = key) |>
  select(iso3c, country, indicator_code, indicator_name, sdg, unit,
         target_2030, year, value, note, indicator_wdi_name,
         last_updated, access_date) |>
  arrange(sdg, indicator_code, country, year)

stopifnot(nrow(clean) == nrow(expected))

# Notes in config.yml that match no row, e.g., a typo in a code or a year.
notes_unmatched <- anti_join(value_notes, expected, by = key)
# Notes that point at an empty cell. The note is still kept.
notes_on_missing <- clean |> filter(!is.na(note), is.na(value))

# ---- missingness summary -----------------------------------------------
missingness <- clean |>
  summarise(
    years_expected   = n(),
    years_with_value = sum(!is.na(value)),
    first_year       = if (any(!is.na(value))) min(year[!is.na(value)]) else NA_integer_,
    last_year        = if (any(!is.na(value))) max(year[!is.na(value)]) else NA_integer_,
    missing_years    = str_flatten_comma(year[is.na(value)]),
    .by = c(iso3c, country, indicator_code, indicator_name, sdg)
  ) |>
  mutate(share_missing = 1 - years_with_value / years_expected) |>
  arrange(sdg, indicator_code, country)

# ---- write -------------------------------------------------------------
out_dir <- here::here(cfg$paths$processed)
dir.create(out_dir, showWarnings = FALSE, recursive = TRUE)
write_csv(clean, file.path(out_dir, "eca_sdg_clean.csv"), na = "")
write_csv(missingness, file.path(out_dir, "missingness_summary.csv"), na = "")

# ---- report ------------------------------------------------------------
cat("\n== Rows ==\n")
cat("Raw file:                  ", n_raw, "\n")
cat("Expected (ind x ctry x yr):", nrow(expected), "\n")
cat("Clean table:               ", nrow(clean), "\n")
cat("Expected but not in raw:   ", nrow(not_in_raw), "\n")
cat("In raw but not expected:   ", nrow(not_expected), "(dropped)\n")

cat("\n== Country names: API vs config.yml ==\n")
mismatch <- name_check |> filter(is.na(api_name) | is.na(country) | api_name != country)
if (nrow(mismatch) == 0) cat("All", nrow(name_check), "match.\n") else print(mismatch)

cat("\n== Values ==\n")
cat("Cells with a value:", sum(!is.na(clean$value)), "of", nrow(clean),
    sprintf("(%.1f%% missing)\n", 100 * mean(is.na(clean$value))))

cat("\n== Missing share by indicator ==\n")
clean |>
  summarise(with_value = sum(!is.na(value)), cells = n(),
            .by = c(indicator_code, indicator_name)) |>
  mutate(missing = scales::percent(1 - with_value / cells, accuracy = 0.1)) |>
  print(n = Inf, width = Inf)

cat("\n== Country and indicator pairs with no value in any year ==\n")
missingness |> filter(years_with_value == 0) |>
  select(country, indicator_name) |> print(n = Inf, width = Inf)

cat("\n== Value notes ==\n")
cat("Rows with a note:", sum(!is.na(clean$note)), "\n")
if (nrow(notes_unmatched) > 0) {
  cat("Notes in config.yml that match no row:\n"); print(notes_unmatched)
}
if (nrow(notes_on_missing) > 0) {
  cat("Notes on cells with no value:\n")
  print(select(notes_on_missing, country, indicator_code, year))
}

cat("\nWrote data/processed/eca_sdg_clean.csv and",
    "data/processed/missingness_summary.csv\n")
