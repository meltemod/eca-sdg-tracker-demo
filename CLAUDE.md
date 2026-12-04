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
