# ECA SDG Development Tracker

This project is an interactive dashboard about progress on the Sustainable Development Goals (SDGs) in 18 countries. The countries are the ones covered by the UN Development Coordination Office (DCO) for Europe and Central Asia. The data come from the World Bank World Development Indicators (WDI) and cover 2010 to 2024.

The data scripts and the dashboard are written. The dashboard is not published on GitHub Pages yet.

## What the dashboard shows

The dashboard is one HTML file with four tabs.

- The regional overview tab shows the latest value of each indicator for each country in a heatmap. It shows each country's status against the 2030 targets. It lists the countries with the most risk flags, the series that met the target but are moving away from it, and the series with the most improvement.
- The country profiles tab shows the trend of all 10 indicators for one country. You pick the country from a list. The tab compares that country with the regional median and the regional average.
- The trend and foresight tab shows one indicator over time for all countries. It adds a straight line projection to 2030. A card at the top says which indicators have a 2030 target. The line color shows whether a country is off track, improving too slowly, or has met the target but is moving away from it. A table below the charts lists these countries for both trend versions.
- The methodology tab describes the data sources and the methods. It also shows which values are missing and which values to read with care.

Charts with a trend have two buttons. One shows the trend without 2020 and 2021, and the other shows the trend with all years. The dashboard opens on the version without 2020 and 2021. In that version, the colored lines turn grey from the last year before 2020 to the first year after 2021, because the trend does not use those years.

## Countries and indicators

The 18 countries are Albania, Armenia, Azerbaijan, Belarus, Bosnia and Herzegovina, Georgia, Kazakhstan, Kosovo, Kyrgyz Republic, Moldova, Montenegro, North Macedonia, Serbia, Tajikistan, Turkiye, Turkmenistan, Ukraine and Uzbekistan.

The 10 indicators cover SDGs 3, 4, 5, 8 and 10.

| SDG | Indicator | WDI code | 2030 target |
|---|---|---|---|
| 3 | Maternal mortality ratio, per 100,000 live births | SH.STA.MMRT | 70 |
| 3 | Under 5 mortality rate, per 1,000 live births | SH.DYN.MORT | 25 |
| 4 | Primary completion rate, % | SE.PRM.CMPT.ZS | 100 |
| 4 | Gender parity index for primary enrollment | SE.ENR.PRIM.FM.ZS | 1.0 |
| 5 | Women in parliament, % of seats | SG.GEN.PARL.ZS | 50 |
| 5 | Adolescent fertility rate, per 1,000 women aged 15 to 19 | SP.ADO.TFRT | None |
| 8 | GDP per capita growth, annual % | NY.GDP.PCAP.KD.ZG | None |
| 8 | Youth unemployment rate, % of labor force aged 15 to 24 | SL.UEM.1524.ZS | None |
| 10 | Gini index, 0 to 100 | SI.POV.GINI | None |
| 10 | Income share held by the lowest 20%, % | SI.DST.FRST.20 | None |

The targets for maternal mortality and under 5 mortality are the global SDG targets 3.1 and 3.2. The other three targets are the values that full progress on SDG targets 4.1, 4.5 and 5.5 would mean. These three are choices made for this project. All of these settings are in `config.yml`, and the scripts read them from there.

## Requirements

| Tool | Version | Use |
|---|---|---|
| R | 4.6.x | Analysis |
| Quarto | 1.4 or later | Builds the dashboard |
| rig | Any | Optional. Installs and switches R versions. |

The project needs no API keys or other secrets. You do not need a `.env` file.

## Setup

Run this command from the project root.

```bash
Rscript scripts/00-setup.R
```

The script installs the R packages listed in `DESCRIPTION` and records their versions in `renv.lock`. If you cloned the repository, the same script installs the recorded versions.

## Running the pipeline

Run the scripts in order from the project root.

```bash
Rscript scripts/01-fetch-data.R   # download WDI data to data/raw/ (add --refresh to download again)
Rscript scripts/02-clean.R        # write the clean table and the missingness summary to data/processed/
Rscript scripts/03-analysis.R     # write the analysis tables to data/processed/ and outputs/tables/
Rscript scripts/04-figures.R      # save the static charts to outputs/figures/ as PDF and PNG
quarto render                     # build _site/dashboard.html
```

The chart code is in the `R/` folder. `R/charts.R` holds the static charts, and script 04 and the dashboard both use it. `R/widgets.R` holds the interactive charts for the dashboard.

To view the dashboard, open `_site/dashboard.html` in a browser. The file holds all its scripts and data, so it works without a server.

If you run R from another folder, R does not read `.Rprofile`, and the project packages are not loaded.

## Exploratory analysis

The folder `scripts/eda/` holds analyses that are not part of the pipeline. The dashboard does not use them.

`scripts/eda/clusters.R` groups the countries with k-means on their latest values, as the fourth layer of the analysis plan asks. We ran the analysis as planned. The results give only weak evidence that the countries form groups, so the analysis and the dashboard do not report them. The reasons:

- The groups are weak. The best split, into 2 groups, has a mean silhouette width of 0.28, and 3 to 6 groups give 0.24 to 0.26. Kaufman and Rousseeuw (1990) read 0.26 to 0.50 as a weak structure that could be artificial.
- The groups mostly repeat geography. One group is Central Asia, Azerbaijan and Moldova, and the other is the rest of the region.
- The indicator that separates the groups most is youth unemployment. A low rate in Central Asia can come from informal work and low labor force participation, not from good jobs. The values are also ILO modeled estimates.
- With groups this weak, the results cannot support a claim about which group needs what kind of support, which is what the plan wanted the groups for.

Run the script after script 03. It writes its tables and its chart to `outputs/eda/`.

```bash
Rscript scripts/eda/clusters.R
```

## Repository layout

```
.
├── config.yml          Countries, indicators, targets and years
├── DESCRIPTION         R packages the project uses (edit this to add one)
├── renv.lock           Exact package versions (generated, do not edit)
├── dashboard.qmd       The dashboard
├── dashboard.css       Dashboard styles, mostly for small screens
├── dashboard-after.html  Script that marks wide tables on small screens
├── _quarto.yml         Quarto settings
├── CLAUDE.md           Rules for the Claude Code agent
├── CITATION.cff        Citation details
├── .claude/            Claude Code skills and notes (hidden folder)
├── scripts/            Numbered pipeline scripts
│   └── eda/            Exploratory analyses, not part of the pipeline
├── R/                  Chart code that script 04 and the dashboard share
├── data/
│   ├── raw/            Downloaded data, not committed
│   ├── interim/        Intermediate files, not committed
│   └── processed/      Clean tables for analysis, committed
├── outputs/
│   ├── figures/        Saved charts, committed
│   ├── tables/         Saved tables, committed
│   └── eda/            Output of scripts/eda/, committed
├── reports/            Other Quarto documents
└── docs/plans/         The analysis plan
```

## Claude Code setup

This project uses Claude Code, an AI tool that can write code and run it. Claude Code wrote code and text for this project under the rules below.

### Rules for using Claude Code

The rules are in the file `CLAUDE.md`. Claude Code reads this file at the start of every session.

- Claude Code reads the analysis plan in `docs/plans/analysis_plan.md` before it writes code.
- Claude Code runs the scripts in numbered order. It stops after each script, and the author reviews the result before the next script runs.
- Claude Code takes every setting from `config.yml`. It does not type a setting into a script, e.g., the list of countries.
- Claude Code runs the checks in the `datacheck` skill after every change to the data. It reports problems and does not fix them without the author's approval.
- Claude Code does not fill in missing values.
- The author makes every choice about the methods and the dashboard. Each choice that is not obvious has a row in the decision log, with the reason.
- Claude Code commits and pushes only when the author asks.
- When the author corrects Claude Code, Claude Code writes the lesson in `.claude/napkin.md`. Claude Code reads this file at the start of later sessions.
- All prose follows the `plain-writing` skill, including this README.

### Skills

The folder `.claude/skills/` holds four skills. They are copied from [letitbk/claude-academic-setup](https://github.com/letitbk/claude-academic-setup) at commit 26533ce, under the MIT License.

- `viz` sets the rules for charts, e.g., colors that people with color blindness can read.
- `datacheck` sets the checks to run on data before analysis and after every change to the data.
- `napkin` keeps short notes on corrections and lessons in `.claude/napkin.md`.
- `plain-writing` sets the style for prose, including this README.

The `.claude` folder is hidden in Finder because its name starts with a dot. To show it, press Cmd+Shift+. in Finder.

## Data rules

- The scripts save each download in `data/raw/` with the download date in the file name.
- Missing values stay missing. The scripts report them and do not fill them in.
- Projections to 2030 are straight lines fitted to past values. Each projection line has a label, and the methodology tab lists the limits of the method.

## Decision log

Add a row here for each choice that is not obvious, with the reason.

| # | Decision | Reason |
|---|---|---|
| 1 | Use R 4.6, not 4.4 | R 4.6.1 is the installed version. A 4.4 pin would give a warning at every setup, and `renv.lock` would still record 4.6. |
| 2 | Use the code XKX for Kosovo | Kosovo has no ISO 3166 code, so the countrycode package returns no match. The World Bank uses XKX. |
| 3 | Use the World Bank spelling for country names | The World Bank API uses "Kyrgyz Republic" and "Turkiye". The same names in config.yml and the data mean that no renaming step is needed. |
| 4 | Cap primary completion at 100 when checking the target and in the exploratory clustering | WDI reports a gross rate, so values go up to 135. A value above 100 counts as meeting the target, and it does not count as better than 100 in the clustering. The data keep the reported value. |
| 5 | Keep odd values and flag them | Kosovo's Gini of 57.4 in 2020 and Moldova's youth unemployment of 1.8% in 2021 look odd. They are what WDI reports. The data keep them, and the methodology tab lists them. |
| 6 | No trend for GDP per capita growth | A growth rate already measures change, so a trend in it does not show progress. The dashboard shows the series without a projection or risk flags. |
| 7 | Gender parity counts as met from 0.97 to 1.03 | This is the range UNESCO uses for parity. |
| 8 | Moved to exploratory analysis by row 22. Cluster 17 countries on 6 indicators | Kosovo has no latest value for 5 of the 9 indicators used for clustering, so it is left out. Gender parity, Gini and income share have gaps, so they are left out. GDP growth is left out because one year swings too much. |
| 9 | Run every trend check twice, with all years and without 2020 and 2021 | COVID values distort some straight lines, e.g., Armenia's maternal mortality rose to 57 in 2021 and fell to 19 in 2023. The dashboard shows both versions. The latest value always uses all years. |
| 10 | Open the dashboard on the trend without 2020 and 2021 | COVID values move some straight lines a lot, so the version without them is the default. A button switches to the version with all years. |
| 11 | Use a dot plot, not a radar chart, in the country profiles | A dot plot puts all 10 indicators on one scale and is easier to read. Each dot is the country's position between the worst and best latest value in the region. |
| 12 | Count gender parity values from 0.97 to 1.03 as best in the heatmap | Coloring by distance from 1 made small differences inside the parity range look like gaps. |
| 13 | Moved to exploratory analysis by row 22. Show the groups of countries on adolescent fertility and youth unemployment, in their own units | The first chart showed standardized scores, which a reader without statistics training cannot read. Of all pairs of the 6 clustering indicators, this pair separates the two groups most clearly, with no country closer to the other group. The pair is set in config.yml. |
| 14 | Replaced by row 18. Compare the latest value with the trend line, not with one earlier value, and ignore shortfalls within the usual variation | A single unusual year flagged series that were improving, e.g., Kyrgyz primary completion was 107 in 2019 against 94 to 98 in other years, so 98.3 in 2024 counted as a reversal. The new rule cut the stall and reversal flags from 56 to 24. The cut-off is noise_multiplier in config.yml. |
| 15 | Rename "Needs attention" to "Improving too slowly" and add it as a risk flag | A series that improves too slowly to meet its 2030 target showed only in the status chart, so the trend tab gave no warning, e.g., Turkmenistan's under-5 mortality projects to 37 against a target of 25. The flag colors match the status chart. |
| 16 | Replaced in part by row 18. Show the 2030 status and the last years as two separate things in the trend charts and the flags table | They answer different questions, and one series can have one of each, e.g., Bosnia and Herzegovina's under-5 mortality has met the target but reversed. Line color shows the 2030 status. A marker on the last value shows a stall or reversal, and an open circle shows the trend line level it was compared with. |
| 17 | Weight recent years more in the trend line, and start the projection at the last reported value | With equal weights, a recent change of direction barely moved the line, e.g., Turkmenistan's under-5 mortality was flat at 43 to 44 until 2019 and then fell to 39. A year's weight halves every 5 years back (trend_half_life_years in config.yml). Starting at the last value removes the gap between the last point and the dashed line. The projection is still a straight line. |
| 18 | Remove the stall and reversal flags | Two kinds of flag, one for 2030 and one for the last years, made the trend charts and the flags table hard to read. The weighted trend line already gives recent years more weight, so a recent slowdown lowers the projection and can change the 2030 status. The risk flags are now off track and improving too slowly. |
| 19 | Replaced by row 20. Count a latest value that meets the target as target met, even if the projection leaves the target | The reported value is more certain than a straight line projection. Moldova's gender parity is 0.99 in 2021, but without 2020 and 2021 its line falls to 0.87 by 2030. The methodology tab and the gender parity chart explain the rule. |
| 20 | Add the status "Target met, moving away", and do not count it as a risk flag | Some series meet the target now, but their straight line misses it in 2030, e.g., Moldova's gender parity. "Target met" alone hid this. The target is met now, so the status shows in the charts and the flags table but not in the risk flag count. In the trend without 2020 and 2021, 7 series have this status, and 6 are gender parity. |
| 21 | On a phone, keep each chart at its desktop width and let the reader swipe sideways | Quarto gives every chart a height of 400 pixels on a small screen, so the heatmap, the status chart and the country profiles could not be read. Each chart now has its own height on a small screen, and a note says when it scrolls sideways. The trend charts change their layout instead, e.g., a tick every 5 years. The rules are in dashboard.css. |
| 22 | Run the groups of countries as planned, but report them only as exploratory analysis in scripts/eda/clusters.R | The results give weak evidence for groups (mean silhouette width 0.28), the groups mostly repeat geography, and the youth unemployment axis can make Central Asia look better than it is. Weak groups cannot support a claim about which group needs what support. The plan's fourth layer was carried out, and the evidence was not strong enough to report. See the section on exploratory analysis. |
| 23 | In the trend without 2020 and 2021, draw a colored line in grey from the last year before 2020 to the first year after 2021 | Without those years, the projection starts at the last value before 2020, e.g., 2019 for Moldova's gender parity, while the colored line went on to 2021. The chart looked wrong. The grey part shows which years the trend leaves out, and the legend and the hover say so. |
| 24 | Count a series with a target range as on track if its straight line enters the range by 2030 | A line that moves fast toward 1 can cross the gender parity range of 0.97 to 1.03 and end on the other side. Before, only the 2030 value was checked, so such a line counted as improving too slowly. No series in the current data does this, so the counts did not change. The status "target met, moving away" still uses the 2030 value. |
| 25 | Take the examples in the dashboard text and the axis years from the data and config.yml | Numbers typed into the text, e.g., Armenia's maternal mortality of 57 in 2021, go out of date after a new download. The examples are now the largest case in the data, and the year labels on the axes follow the period in config.yml. |

## Known gaps

- The dashboard is not published on GitHub Pages yet.
- The PDF charts do not embed their fonts. This machine has no Ghostscript and no XQuartz, so script 04 falls back to the basic PDF device. The PNG charts are not affected.

## License and citation

The code is under the MIT License. See `LICENSE`. To cite this project, use `CITATION.cff` or the "Cite this repository" button on GitHub.
