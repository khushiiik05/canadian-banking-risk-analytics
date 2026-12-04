# Power BI Dashboard – Build Guide

This guide builds a 5-page report from the curated CSVs in `data/curated/`.
Every number has already been calculated and checked in SQL. Power BI is the presentation layer,
plus the forecast (projection) of Canadian mortgage delinquency.

**One rule to keep:** Home Credit (international consumer loans) and CMHC (Canadian mortgages) are
separate analyses. Never put them in the same chart, and never create a relationship between them.

Files in this folder:
| File | What it is |
|---|---|
| `theme.json` | Colours and fonts (accessible, colour-blind-checked palette) |
| `measures.dax` | Every DAX measure, each with the value you should see |
| `dashboard_build_guide.md` | This guide |

Time needed: about 3–4 hours the first time.

---

## Step 0 – Set up (10 min)

1. Install **Power BI Desktop** (free, Windows): Microsoft Store → "Power BI Desktop".
2. Unzip the data package into a folder, e.g. `C:\RiskProject\curated\`.
3. Open Power BI Desktop → blank report.
4. **File → Options and settings → Options**
   - *Current file → Data Load*: **untick "Autodetect new relationships after data is loaded"**.
     We will create the relationships ourselves; auto-detection would link tables wrongly.
   - *Current file → Regional settings*: Locale = **English (Canada)** or English (United States).
     The CSVs use `.` as the decimal point and ISO dates (`2026-06-30`).
     A French locale would read `0.25` incorrectly.
5. **View → Themes → Browse for themes** → select `theme.json`.

## Step 1 – Load the data (15 min)

**Home → Get data → Text/CSV**. Load the files below one at a time and click **Load**, not Transform.
Power BI names each table after its file (e.g. `hc_applicant_risk`). Keep these names, because the DAX uses them.

| Load these | Used on page |
|---|---|
| `hc_applicant_risk.csv` (slim download version: the 13 columns the report uses, 35 MB; about 1 min) | 1, 2 |
| `hc_applicant_score.csv` | 1, 4 |
| `hc_portfolio_kpis.csv`, `hc_segment_risk.csv` | 1, 2 |
| `hc_factor_risk.csv`, `hc_factor_iv.csv` | 3 |
| `hc_risk_band_summary.csv`, `hc_cutoff_strategy.csv`, `hc_scorecard_points.csv`, `hc_band_performance.csv`, `hc_scorecard_fairness.csv` | 4 |
| `cmhc_geography.csv`, `cmhc_delinquency_rate.csv`, `cmhc_delinquency_summary.csv` | 1, 5 |
| `cmhc_market_share.csv`, `cmhc_nonbank_arrears.csv`, `cmhc_risk_mix.csv` | 5 |

You do not need `cmhc_mortgage_industry.csv`: it is the full long table that the three CMHC views above come from.

**Check the data types** (Table view; click a column and look at *Column tools → Data type*):
- `quarter_end`, `quarter_start` (cmhc_delinquency_rate) and `reporting_date` (all cmhc tables) → **Date**
- `sk_id_curr` → **Whole number**
- True/false columns (e.g. `has_bureau_history`, `complete_group`) arrive as **text `t` / `f`**.
  That is how PostgreSQL writes booleans. Leave them as text; the DAX compares to `"t"`.

## Step 2 – Relationships (5 min)

**Model view → Manage relationships → New**. Create only these three:

| From | To | Cardinality | Filter direction |
|---|---|---|---|
| `hc_applicant_risk[sk_id_curr]` | `hc_applicant_score[sk_id_curr]` | One to one | Both |
| `cmhc_geography[geography]` | `cmhc_delinquency_rate[geography]` | One to many | Single |
| `cmhc_geography[geography]` | `cmhc_delinquency_summary[geography]` | One to one | Both |

All other tables stay **unconnected on purpose**. They were already summarised in SQL (one row per
segment, band or quarter), so each one feeds its own visuals directly.

## Step 3 – Measures (20 min)

1. **Home → Enter data** → name the table `_Measures` → Load. (This is a home for measures, so they don't get mixed into the data tables.)
2. Select `_Measures` → **New measure**. Paste each measure from `measures.dax`, one at a time.
3. Set the format shown in the comment (e.g. Percentage, 2 decimals) under *Measure tools*.
4. Create the **what-if parameter** *before* the four cut-off measures (instructions are in `measures.dax`, Part B).
5. After everything is added, delete the placeholder `Column1` from `_Measures`.

**Validation (do not skip):** put each measure in a Card and compare with the `expected` comment.
For example, Applicants = 307,511, Difficulty Rate = 8.07%, Approval Rate at Cutoff (540) = 79.27%.
If one doesn't match, the cause is usually a wrong data type or a missing relationship.

## Step 4 – Pages

Canvas: 16:9, 1280 × 720. Every page has a title text box at the top left and a one-line subtitle
saying which source it uses. Put slicers in one row under the title.

Colour rules (already in the theme):
- Series colours come in a fixed order: blue, orange, aqua, yellow, magenta. Don't change colours per visual.
- Risk bands A→E use the **blue ramp** (light = A, lowest risk; dark = E). Set these manually in *Format → Columns → Colors*:
  A `#84b9f3`, B `#519ced`, C `#2370cd`, D `#1757ac`, E `#0e3d7e`.
- The lighter colours (orange, aqua, yellow, magenta) are low-contrast on white, so **turn on data labels**
  wherever they are used.
- Never use a dual-axis (line-and-column with two scales) chart. Make two charts instead.
- Keep gridlines light and remove chart borders you don't need. Don't label every point.

---

### Page 1 – Executive Summary

Two clearly separate panels. Draw a rectangle (light grey border) behind each and label it.

**Left panel: "Consumer loan portfolio – Home Credit (international lender, undisclosed currency)"**
| Visual | Field(s) |
|---|---|
| 4 cards | `[Applicants]`, `[Difficulty Rate]`, `[Exposure with Difficulty %]`, `[Median Payment-to-Income]` |
| Clustered column | X `hc_risk_band_summary[risk_band]`, Y `difficulty_rate_pct`. Data labels on. Title: "Payment-difficulty rate by risk band" |
| Text box | "Band E holds 47.8% of all payment difficulties but only 15.9% of exposure." |

**Right panel: "Canadian mortgage market – CMHC (CAD)"**
| Visual | Field(s) |
|---|---|
| 3 cards | `[Latest Delinquency Rate]` and `[Delinquency YoY Change (pp)]`, both with a page-level filter `cmhc_geography[geography]` = Canada, plus `[Non-bank 90+ Day Arrears Rate]` filtered to `reporting_date` = 2026-06-30 |
| Line chart | X `cmhc_delinquency_rate[quarter_end]`, Y `[Delinquency Rate (90+ days)]`, visual filter geography = Canada. Title: "Canada 90+ day mortgage delinquency" |
| Text box | "Ontario delinquency is 0.30%, 2.3× its 2019 level." |

Expected values: 307,511 · 8.07% · 7.52% · 16.3% · 0.25% · +0.03 pp · 0.30% (0.295%).

### Page 2 – Portfolio Risk (Home Credit)

Slicer: `hc_segment_risk[dimension]`, single select, dropdown. Default "Housing type".
Add a visual-level filter `small_segment` = `f` so tiny segments don't distort the ranking.

| Visual | Field(s) | Notes |
|---|---|---|
| Bar chart (horizontal) | Y `segment`, X `lift` | Sort by lift descending. Add a constant line at 1.0 (Analytics pane), labelled "Portfolio average". Data labels on |
| Bar chart (horizontal) | Y `segment`, X `pct_of_exposure` | Same order. Title: "Share of credit exposure" |
| Table | `segment`, `applicants`, `difficulty_rate_pct`, `lift`, `pct_of_exposure` | Conditional formatting on `lift`: background, diverging blue `#257de0` (min) → grey `#efefef` (1.0) → red `#ec4647` (max) |

Two side-by-side bars instead of one dual-axis chart: risk (lift) and size (exposure) use different scales.

Interpretation text box: "Renters (1.53×) and people living with parents (1.45×) are the riskiest housing groups.
Laborers are 17.1% of exposure at 1.31× lift: a concentration risk."

The two "descriptive only" dimensions (gender, age band) are shown for monitoring only. They are not used in the scorecard.

### Page 3 – Repayment Behaviour (Home Credit)

Slicer: `hc_factor_risk[factor]`, single select. Default "Credit card: avg utilization".

| Visual | Field(s) | Notes |
|---|---|---|
| Column chart | X `bin`, Y `difficulty_rate_pct` | Bins start with a number, so they sort in risk order (sort axis by `bin` ascending). Constant line at 8.07 = portfolio rate |
| Bar chart | `hc_factor_iv`: Y `factor`, X `information_value` | Sorted descending. Constant lines at 0.02 (useful) and 0.10 (medium) |
| Card | `hc_factor_risk[information_value]` (Average) | Shows the selected factor's IV |

Text box: "Above 90% card utilization → 19.3% difficulty rate vs 5.4% at 0%. Affordability ratios (IV < 0.02) add little."

### Page 4 – Scorecard & Approval Strategy (Home Credit)

| Visual | Field(s) | Notes |
|---|---|---|
| Slicer | `Score Cutoff` (what-if parameter), default 540 | |
| 4 cards | `[Approval Rate at Cutoff]`, `[Bad Rate of Approved]`, `[Bads Avoided %]`, `[Goods Declined %]` | They change as the slider moves. Validation sample only |
| Line chart | `hc_cutoff_strategy`: X `cutoff`, Y `approval_rate_pct` and `pct_of_bads_avoided` | Both are % of 0–100, so one axis is correct. Add an X constant line at 540. Title: "Trade-off: approvals vs bads avoided" |
| Clustered column | `hc_band_performance`: X `risk_band`, Y `bad_rate_pct`, Legend `sample` | Shows dev and val agree (the model is stable). Two series = blue and orange |
| Table | `hc_scorecard_points`: `factor`, `bin`, `points` | The scorecard itself. Conditional formatting on points (diverging) |
| Table | `hc_scorecard_fairness`: `attribute`, `grp`, `avg_score`, `pct_flagged_d_e`, `actual_bad_rate_pct` | Title: "Fairness monitoring (validation sample)" |

Text box (model facts): "Validation AUC 0.736 · Gini 0.471 · KS 0.345 · PSI 0.00006 (stable). Protected attributes
(gender, age, family status, children) are not scorecard inputs."

### Page 5 – Canadian Mortgage Market (CMHC) + Projection

Slicer: `cmhc_geography[geography]`, single select, default **Canada**. Optional slicer `geo_level`.

| Visual | Field(s) | Notes |
|---|---|---|
| **Line chart + forecast** | X `cmhc_delinquency_rate[quarter_end]`, Y `[Delinquency Rate (90+ days)]` | See forecast settings below |
| Bar chart | `cmhc_delinquency_summary`: Y `geography`, X `latest_rate_pct`. Filter `geo_level` = Province | Sorted descending. Title: "90+ day delinquency by province, 2026 Q2" |
| Bar chart | Same, filter `geo_level` = Metropolitan area, Top N = 10 by `change_vs_2019_pp` | Title: "Cities with the largest rise vs 2019 (pp)" |
| 100% stacked area | `cmhc_market_share`: X `reporting_date`, Y `value_outstanding_cad`, Legend `lender_type` | Title: "Who holds Canada's mortgages" |
| Line chart | `cmhc_market_share`: X `reporting_date`, Y `[Insured Share]`, Legend `lender_type` | Title: "Insured share by lender type" |
| Line chart | `cmhc_nonbank_arrears`: X `reporting_date`, Y `[Non-bank 90+ Day Arrears Rate]` | Title: "Non-bank lenders: 90+ day arrears" |
| Line chart | `cmhc_risk_mix`: X `reporting_date`, Y `[High Debt-Service Share (TDSR >= 40%)]`, Legend `lender_type` | Title: "Share of balances with debt service ratio ≥ 40%" |

The geography slicer should only filter the delinquency visuals. Select the slicer → **Format → Edit interactions**
→ set the market-share, arrears and TDSR visuals to **None**.

#### Forecast settings (the projection)
Select the delinquency line chart → **Analytics pane (magnifying glass) → Forecast → On**:

| Setting | Value | Why |
|---|---|---|
| Units | Points | One point = one quarter |
| Forecast length | **4** | One year ahead (2026 Q3 – 2027 Q2) |
| Ignore the last | 0 | Use all data up to 2026 Q2 |
| Confidence interval | 95% | Shaded band = range of likely values |
| Seasonality | **4** | Quarterly data that is not seasonally adjusted, so the pattern repeats every 4 points |

Requirements: the X axis must be **Continuous** (Format → X axis → Type = Continuous), and there must be
**no Legend field**. The forecast works on one series at a time, which is why the geography slicer is single-select.

Add this text box under the chart:
> *Projection: Power BI exponential smoothing on 56 quarters (2012 Q3–2026 Q2). It extends past patterns
> and does not model interest rates, unemployment or policy changes. Use as a directional view, not a prediction.*

Optional: add the same forecast (length 4, seasonality 4) to the non-bank arrears chart (26 quarters from 2020 Q1).

---

## Step 5 – Finish and send for review

1. **View → Page view → Fit to page**. Check that nothing overlaps and every chart has a title.
2. Check the cards against the expected values listed on each page.
3. Save as `Canadian_Banking_Risk.pbix`.
4. Take a screenshot of each page (Windows: `Win + Shift + S`) and send them to me for review.
   Also note the forecast values for Canada 2026 Q3–2027 Q2: hover over the forecast line to see them.
5. For GitHub, the screenshots go in `reports/screenshots/`. The `.pbix` holds the full dataset, so don't commit it (about 30+ MB).
   I'll add the screenshots to the README.

## Troubleshooting
| Problem | Fix |
|---|---|
| A measure shows an error about a table name | The table was renamed on load. Rename it back to the CSV name |
| Rates are 100× too big or too small | The source columns ending `_pct` are already percentages (8.07 = 8.07%). Format them as decimal numbers, or use the measures, which divide by 100 |
| Forecast option is greyed out | X axis is not continuous, or a Legend field is set |
| Numbers like 0.25 show as 25 | Wrong locale; see Step 0.4, then reload |
| Cut-off cards are blank | The what-if parameter is not created, or it is named differently from `Score Cutoff` |
