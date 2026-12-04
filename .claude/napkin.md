# Napkin

## Corrections
| Date | Source | What happened | Use next time |
|---|---|---|---|
| 2026-12-04 | User | Country profile showed negative youth unemployment and odd hovers. Nested plotly subplot() renumbered the axes in text order (y, y10, y2), so data sat under the wrong titles. | Do not nest subplot(). Give each panel its own axis pair with explicit domains, and check with JS that each panel's data matches its title. |
| 2026-12-04 | User | Dot plot hover showed the country's value (15) next to the regional average's position (0.68). | Every marker in one chart shows the same quantities on hover. |
| 2026-12-04 | User | Heatmap labels squeezed together in a narrow window. | Tilt column labels and move the color bar below the chart. Test at 1,000 px and 760 px widths. |
| 2026-12-04 | User | The group chart showed standardized scores, which a general reader cannot read. | Show results in the indicators' own units. For a 2D view of groups, plot the pair of real indicators that separates the groups best, not PCA axes. |
| 2026-12-04 | User | Kyrgyz primary completion was flagged Reversed while rising, because a 2019 spike (107) was the comparison point. | Compare with the trend line's level, not one earlier value. Test a proposed rule on the real flags before promising its effect. A noise cut-off alone did not fix this case. |
| 2026-12-04 | User | config.yml used "Kyrgyzstan" and "Türkiye". The API uses other names. | Use the World Bank API spelling for country names everywhere: "Kyrgyz Republic" and "Turkiye". |

## Preferences
- Follow the plain-writing skill for README and other prose.
- Pause for review after each numbered script. Do not run ahead.
- The user reviews the code before each next step. Do not commit a script until the user approves it.

## Useful patterns
- Test the phone layout by loading the dashboard in a 390px iframe on the same local server. resize_window does not shrink a maximized Chrome window.
- Run R from the project root so .Rprofile activates renv.
- After adding a package to DESCRIPTION, run `Rscript scripts/00-setup.R` to install it and snapshot renv.lock.
- Use str_flatten_comma(x, last = " and ") for any list in prose.
- Check the rendered dashboard in Chrome through a local server, and add ?v=N to the URL after each render so the browser does not show an old copy.
- Run the datacheck on the raw file with a parser. Check the row count against indicators x countries x years, duplicate keys, the API indicator names, value ranges, and extremes by country.

## Failed patterns
- format(x, nsmall = 1) on a vector pads every value to the widest one, which put spaces in the flag text. Use sprintf('%.*f', digits, x).
- A short name with a comma, e.g., "Gender parity, primary", reads badly inside a sentence. Use the full indicator name in prose.
- Quarto ignores height on a `## Row {.tabset}`. The trend charts were 400px tall on desktop. Set `.card.tabset { min-height }` in dashboard.css.
- On a phone, Quarto gives every htmlwidget 400px. Use min_width(px, mobile_px, hint) in R/widgets.R, which sets the height through dashboard.css.
- Percent row heights on a scrolling Quarto dashboard page gave tiny plotly widgets and "axis scaling" errors. Use fixed px heights.
- Plotly source notes placed with paper coordinates were cut off or hit the axis title. Anchor them at y = 0 with a pixel yshift, and raise the bottom margin.
- In an inline R chunk in Quarto, a double quote inside str_glue("...") ends the chunk early. Use single quotes inside.
- A reversal rule of "any drop" flagged rounding noise, e.g., a GPI change of 0.01. A drop must be larger than the stall threshold to count as a reversal.

## Project notes
- The project pins R 4.6, not 4.4 as the first plan said. R 4.6.1 is the installed version.
- countrycode returns NA for Kosovo with "country.name" to "iso3c". The World Bank code for Kosovo is XKX. Use `custom_match = c(Kosovo = "XKX")`.
- Skills in .claude/skills/ come from letitbk/claude-academic-setup at commit 26533ce.
- The .claude folder is hidden in Finder. When pointing the user to skills, give clickable paths.
- wbstats::wb_data with return_wide = FALSE returns a row for every indicator x country x year, with NA where there is no value. Count values with !is.na(value), not rows.
- Join on iso3c, not on country names.
- cairo_pdf fails here because XQuartz is missing. save_figure() falls back to pdf(), which does not embed fonts and writes "-" as a Unicode minus.
- Do not split a label on commas to count things. "Gender parity, primary" has a comma. Count rows instead.

## Datacheck of the raw pull (wdi_eca_sdg_2026-12-04.csv)
- 2,700 rows, as expected (10 x 18 x 15). No duplicate indicator x country x year keys. Years 2010 to 2024.
- The API indicator names match the intended indicator for all 10 codes.
- Missing values are NA. No coded missings such as -99.
- The columns unit and obs_status are empty for every row. WDI last_updated is 2026-11-11.
- Kosovo has no value for 5 indicators: maternal mortality, primary completion, gender parity, women in parliament, youth unemployment. Kosovo misses 79 of 150 cells.
- Bosnia and Herzegovina has no gender parity values. Azerbaijan and Turkmenistan have no Gini or income share values.
- Maternal mortality ends in 2023. Gender parity ends in 2021. Gini and income share miss 94 of 270 cells each.
- Values to flag, not change: Kosovo Gini 44.6 (2018), 57.4 (2020), 49.4 (2021). Moldova youth unemployment 1.8% (2021). Bosnia and Herzegovina youth unemployment up to 65.2%.
- Youth unemployment is an ILO modeled estimate. Maternal mortality is a UN modeled estimate. Say so in the methodology tab.

## Decisions
- The clustering (plan layer 4) was run as planned and moved to scripts/eda/clusters.R and outputs/eda/ because the evidence for groups is weak (silhouette 0.28, follows geography, youth unemployment misleads). Frame it as "executed, weak evidence, so not reported", not as skipping the plan. CLAUDE.md and the plan stay as they are. Do not add the groups back without asking.
- Script 01 keeps the columns unit and obs_status. Script 02 drops them.
- Primary completion is a gross rate and reaches 135. In script 03, cap the value at 100 when checking the target and in the clustering. Keep the reported value in the data.
- Women in parliament stays "higher is better". The user decided not to treat it as a parity indicator.
- Keep the odd values above in the data and flag them in the methodology tab. Do not drop or change them.
- The odd values are listed under value_notes in config.yml. Script 02 joins them as the note column. Add new notes there, not in a script.
- Analysis rules and thresholds for script 03 are in config.yml (better, cap_for_target, target_band, analyze_trend, and the analysis section). Change them there, not in the script.
- Dashboard: trend charts open on the version without 2020 and 2021, with a button for all years. Country profiles use a dot plot, not a radar chart. Script 04 saves the core set of static figures.
- Trend line is weighted least squares (weight halves every trend_half_life_years back). The projection starts at the last reported value and follows that slope. The user chose this after Moldova GPI showed a gap between the last value and the old projection. Re-check dashboard text that names countries after any change to this rule.
- The user removed the stall and reversal flags because they made the dashboard too complex. The only risk flags are Off track and Improving too slowly, both taken from the 2030 status. Do not add a second kind of flag without asking.
- Status "Target met, moving away" (purple, square): latest value meets the target but the 2030 projection does not. The user chose a status, not a flag, and it is not counted in the risk flag value box or the most-flags list. It shows in the charts, the flags table and its own takeaway list.
- Show ratio projections with 3 decimals (fmt_value precise = TRUE). With 2 decimals, North Macedonia's 1.034 showed as 1.03 and looked inside the 0.97 to 1.03 range.
- Every trend check in script 03 runs twice: all years, and without the years in analysis$covid_years (2020 and 2021). The user asked for both versions. eca_sdg_analysis.csv has a trend_version column, so filter on it before counting.
- A target range is reached if the straight line from the last value to the 2030 value enters the range (reaches_target_2030 in script 03), not only if the 2030 value is inside it.
- Examples in dashboard text (moving away, COVID spike, silhouette) are chosen from the data in the setup chunk. Do not type country names or values into the prose.
