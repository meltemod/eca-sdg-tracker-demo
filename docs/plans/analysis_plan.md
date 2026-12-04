# ECA SDG Development Tracker — Project Plan

## Purpose

Build an interactive dashboard analyzing SDG progress across the UN DCO Europe & Central Asia region. This is a portfolio piece demonstrating the exact work described in the UN DCO Data Analyst (P-3, Istanbul) job description: data-driven analysis of regional and country-level development trends, strategic foresight, anticipatory analysis, and translating complex information into actionable insights.

## Scaffolding

Generate from Meltem's cookiecutter template (`meltemod/project-template`):

```bash
cookiecutter gh:meltemod/project-template \
  project_name="ECA SDG Development Tracker" \
  author_name="Meltem Odabaş" \
  author_email="me@meltemodabas.net" \
  author_orcid="0000-0001-6123-0676" \
  description="Interactive dashboard analyzing SDG progress and emerging risks across the UN DCO Europe & Central Asia region" \
  use_python=no \
  use_r=yes \
  r_version=4.4 \
  license=MIT
```

This gives us: renv (explicit snapshot), DESCRIPTION for dependencies, config.yml, .Rprofile, data/raw-interim-processed, scripts/, outputs/, reports/, docs/, .gitignore, CITATION.cff.

**After generation, add on top:**
- `CLAUDE.md` — project-level agent rules (see below)
- `.claude/skills/viz/SKILL.md` — ggplot2 visualization standards (from claude-academic-setup)
- `.claude/skills/datacheck/SKILL.md` — data validation checks (from claude-academic-setup)
- `dashboard.qmd` — Quarto dashboard (main output)
- `_quarto.yml` — Quarto project config
- `docs/plans/analysis_plan.md` — this file

### Cherry-picked skills from claude-academic-setup (letitbk)

Copy these four skill folders into `.claude/skills/` at the project level (not global):

```bash
# From the cloned claude-academic-setup repo:
mkdir -p .claude/skills
cp -r path/to/claude-academic-setup/skills/viz .claude/skills/
cp -r path/to/claude-academic-setup/skills/datacheck .claude/skills/
cp -r path/to/claude-academic-setup/skills/napkin .claude/skills/
cp -r path/to/claude-academic-setup/skills/plain-writing .claude/skills/
```

- **viz**: Chart type selection, ggplot2 defaults (theme_minimal, base_size 12), colorblind-safe, grayscale-readable, vector PDF + 300dpi PNG export, verify exported file at final size. Triggers before any chart/plot/figure.
- **datacheck**: Inspect before analyzing, confirm source, profile columns, check after every merge/filter/recode, report problems with suggested fixes. Triggers before analysis, after data transformations.
- **napkin**: Project memory in `.claude/napkin.md`. Tracks corrections, preferences, useful/failed patterns, project notes. Read at session start, updated when mistakes or lessons surface. Keeps the agent from repeating the same error twice.
- **plain-writing**: Plain prose style for README, methodology text, dashboard annotations, and commit messages. Simple words, complete sentences, no dashes, no jargon, no analogies, no filler. Has its own eval checklist (`eval.md`) and a revision diff template (`assets/revision_template.html`).

These are project-scoped: they live in the repo and travel with it. They do not touch global `~/.claude/` settings.

## R Dependencies (declare in DESCRIPTION, then `Rscript scripts/00-setup.R`)

```
Imports:
    tidyverse,
    wbstats,
    plotly,
    here,
    yaml,
    scales,
    countrycode,
    quarto,
    bslib,
    htmlwidgets
```

## config.yml additions

```yaml
project:
  name: "ECA SDG Development Tracker"

paths:
  raw: "data/raw"
  interim: "data/interim"
  processed: "data/processed"
  outputs: "outputs"

period:
  start_year: 2010
  end_year: 2024

region:
  name: "Europe & Central Asia"
  countries:
    - Albania
    - Armenia
    - Azerbaijan
    - Belarus
    - Bosnia and Herzegovina
    - Georgia
    - Kazakhstan
    - Kosovo
    - Kyrgyzstan
    - Moldova
    - Montenegro
    - North Macedonia
    - Serbia
    - Tajikistan
    - Türkiye
    - Turkmenistan
    - Ukraine
    - Uzbekistan

indicators:
  - code: SH.STA.MMRT
    name: Maternal mortality ratio
    sdg: 3
    unit: per 100K live births
    target_2030: 70
  - code: SH.DYN.MORT
    name: Under-5 mortality rate
    sdg: 3
    unit: per 1,000 live births
    target_2030: 25
  - code: SE.PRM.CMPT.ZS
    name: Primary completion rate
    sdg: 4
    unit: "%"
    target_2030: 100
  - code: SE.ENR.PRIM.FM.ZS
    name: Gender parity index (primary enrollment)
    sdg: 4
    unit: ratio
    target_2030: 1.0
  - code: SG.GEN.PARL.ZS
    name: Women in parliament
    sdg: 5
    unit: "%"
    target_2030: 50
  - code: SP.ADO.TFRT
    name: Adolescent fertility rate
    sdg: 5
    unit: per 1,000 women 15-19
    target_2030: null
  - code: NY.GDP.PCAP.KD.ZG
    name: GDP per capita growth
    sdg: 8
    unit: annual %
    target_2030: null
  - code: SL.UEM.1524.ZS
    name: Youth unemployment rate
    sdg: 8
    unit: "% of labor force 15-24"
    target_2030: null
  - code: SI.POV.GINI
    name: Gini index
    sdg: 10
    unit: index (0-100)
    target_2030: null
  - code: SI.DST.FRST.20
    name: Income share held by lowest 20%
    sdg: 10
    unit: "%"
    target_2030: null
```

## Analysis layers

### Layer 1: Current status snapshot
- Latest available value per indicator per country
- Regional average and range
- Color-coded status: on track / needs attention / off track (for indicators with 2030 targets)

### Layer 2: Trend analysis (2010-2024)
- Time series per country per indicator
- Linear trend fit: direction and pace
- Identify accelerating vs. decelerating progress

### Layer 3: Gap and risk assessment (the "foresight" element)
- Simple linear projection to 2030: if current trend continues, will the country reach the target?
- Flag countries where progress has stalled or reversed in the last 3 years
- Highlight widening within-region disparities

### Layer 4: Regional clustering
- Group countries by development profile (k-means on latest indicator values, scaled)
- Identify which cluster needs what kind of support

## Pipeline scripts

All scripts read config.yml for paths, countries, indicators, and period. No hardcoded values.

### scripts/01-fetch-data.R
- Use `wbstats::wb_data()` to pull all indicators for all countries
- Cache to `data/raw/wdi_eca_sdg_YYYY-MM-DD.csv` (date-stamped)
- Log: which indicators have data, which countries are missing

### scripts/02-clean.R
- Read from `data/raw/`, write to `data/processed/`
- Standardize country names with `countrycode` package
- Document missingness: which countries x which indicators x which years
- No silent imputation. If a value is missing, it stays missing.
- Output: `data/processed/eca_sdg_clean.csv`

### scripts/03-analysis.R
- Read from `data/processed/`
- Compute: trend slopes (linear fit per country per indicator), 2030 projections, risk flags, clustering
- Output: `data/processed/eca_sdg_analysis.csv` (enriched with trend columns)
- Output: `outputs/tables/country_clusters.csv`
- Output: `outputs/tables/risk_flags.csv`

### dashboard.qmd
- Read from `data/processed/` (never raw)
- 4 tabs (see Dashboard Design below)
- Self-contained HTML output (no server)

## Dashboard design (Quarto dashboard, 4 tabs)

### Tab 1: Regional Overview
- Heatmap: countries (rows) x indicators (columns), color = latest value relative to target or regional median
- Key takeaway callout boxes: highest risk country-indicator pairs, most improved

### Tab 2: Country Profiles
- Dropdown to select country
- Small multiples: all 10 indicators as sparkline-style trend charts
- Radar/spider chart: country vs. regional average on latest values (normalized)

### Tab 3: Trend & Foresight
- Interactive plotly line charts: select indicator from dropdown, see all countries
- 2030 projection lines (dashed, clearly labeled "Linear projection")
- Risk highlights: countries where last 3 years reversed the longer trend

### Tab 4: Methodology & Data
- Data sources: World Bank WDI, access date
- Indicator definitions and SDG targets used
- Projection method: linear extrapolation on [start_year, latest], limitations stated explicitly
- Missingness summary table
- Reproducibility: link to GitHub repo, instructions to reproduce
- License: MIT

## CLAUDE.md for the project

```markdown
# ECA SDG Development Tracker

## Workflow
1. Read the analysis plan in docs/plans/analysis_plan.md before writing code.
2. Run scripts in numbered order. Do not skip ahead.
3. After each script, pause for review before proceeding.

## Skills (cherry-picked from claude-academic-setup)
- Before any visualization: read and follow .claude/skills/viz/SKILL.md
- Before working with new data or after any merge/filter/reshape: read and follow .claude/skills/datacheck/SKILL.md
- At the start of every session: read .claude/napkin.md (created by .claude/skills/napkin/SKILL.md). Update it when corrected or when a pattern succeeds or fails.
- When writing any prose (README, methodology, dashboard text, commit messages): follow .claude/skills/plain-writing/SKILL.md
- These skills are authoritative for their domains. When they conflict with the rules below, the skill wins.

## R style
- tidyverse throughout. Pipe operator (|>).
- No base R plotting. ggplot2 for static, plotly for interactive.
- here::here() for all file paths.
- yaml::read_yaml("config.yml") for all configuration. No hardcoded country lists, indicator codes, or date ranges.

## Data rules
- All API pulls cached to data/raw/ with date stamp.
- data/raw/ is gitignored. data/processed/ is committed.
- Missing data: report transparently, never impute silently.
- Projections: linear extrapolation only, clearly labeled, limitations stated.
- Run datacheck after every data transformation. Report problems, do not fix without approval.

## Visualization rules
- Follow .claude/skills/viz/SKILL.md for all charts.
- Every chart: clear title, axis labels, source citation ("Source: World Bank WDI, accessed YYYY-MM-DD").
- Colorblind-safe palette (viridis or okabe-ito). Readable in grayscale.
- No 3D charts. No pie charts. No dual axes.
- Interactive charts via plotly::ggplotly() or plot_ly().
- Save every figure from a script to disk (outputs/figures/). Do not leave figures only in a notebook or plot pane.

## Code review checkpoints
After each script, verify:
- 01: Correct WDI codes? All 18 countries? Data cached? Run datacheck on the result.
- 02: Missingness documented? No silent imputation? Country names clean? Run datacheck after merge.
- 03: Trend slopes sensible? Projections reasonable? Clustering interpretable?
- dashboard: All tabs render? Interactivity works? Methodology complete? Open exported HTML at final size.
```

## Code review checklist

### 01-fetch-data.R
- [ ] All 10 WDI codes correct and pulling data?
- [ ] All 18 countries included (check with countrycode)?
- [ ] Time range 2010-2024?
- [ ] Data cached to CSV with date stamp?
- [ ] API errors handled (what if WDI is down)?
- [ ] Console output: summary of what was fetched, what is missing?

### 02-clean.R
- [ ] Missing data documented (which countries x indicators x years)?
- [ ] No silent imputation?
- [ ] Units consistent across countries?
- [ ] Country names standardized via countrycode?
- [ ] Kosovo handled (may not have ISO code)?
- [ ] Output CSV is tidy (long format)?

### 03-analysis.R
- [ ] Trend slopes: direction correct? (decreasing maternal mortality = good)
- [ ] 2030 projections: appropriate baseline period?
- [ ] Risk flags: logic correct for "stalled in last 3 years"?
- [ ] Clustering: number of clusters chosen with reasoning?
- [ ] No misleading aggregations?

### dashboard.qmd
- [ ] All 4 tabs render without errors?
- [ ] Interactive dropdowns work?
- [ ] Charts readable, colorblind-safe?
- [ ] Methodology tab complete and honest?
- [ ] Source citations on every chart?
- [ ] Self-contained HTML (no external dependencies at runtime)?
- [ ] GitHub Pages deployment works?

## How this maps to the JD

| JD requirement | Dashboard demonstrates |
|---|---|
| "data-driven analysis of regional and country-level development trends" | Layers 1-2: status snapshot + trend analysis across 18 ECA countries |
| "strategic foresight and anticipatory analysis" | Layer 3: 2030 projections + risk flagging |
| "identify emerging risks, opportunities" | Layer 3: stalled/reversed indicators, widening disparities |
| "translate complex information into actionable insights" | Tab 1 heatmap + callout boxes: decision-ready summary |
| "data analytics, visualisation and related tools" | R, plotly, Quarto: the exact stack |
| "informing Common Country Analyses" | Tab 2 country profiles: CCA-ready format |
| "supports stronger data capabilities across RCOs" | Methodology tab + open-source repo: reusable by others |

## Timeline

- Step 1: Scaffold from cookiecutter, declare dependencies, renv setup
- Step 2: 01-fetch-data.R -> review
- Step 3: 02-clean.R -> review
- Step 4: 03-analysis.R -> review
- Step 5: dashboard.qmd -> review
- Step 6: README, deploy to GitHub Pages
- Deadline: Before DCO application submission (Dec 12)
