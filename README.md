# Canadian Banking & Financial Risk Analytics

An end-to-end credit risk analytics project using **Python, PostgreSQL, SQL and Power BI**.
It analyses consumer loan portfolios, repayment behaviour and default risk, builds a
machine learning model to predict loan repayment difficulties, and gives context from
aggregate Canadian residential mortgage market data.

> **Status:** Data preparation, SQL risk scorecard (validation AUC 0.736) and SQL analytics complete. Power BI dashboard in progress
> ([build guide](powerbi/dashboard_build_guide.md)). Key findings: [phase3_insights.md](documentation/phase3_insights.md). See the checklist in
> [documentation/project_plan.md](documentation/project_plan.md).

## Business questions
1. Which borrower and loan characteristics are linked to repayment difficulties?
2. How does past repayment behaviour (credit bureau records, instalment history, previous applications) relate to default risk?
3. Can we predict which applicants are likely to have payment difficulties, and explain why?
4. How are Canadian residential mortgage volumes, lender mix and arrears trending over time and by region?

## Data sources
| Source | Level | Used for |
|---|---|---|
| [Home Credit Default Risk (Kaggle)](https://www.kaggle.com/competitions/home-credit-default-risk/data) | Individual loan applications | Loan analytics, risk segmentation, ML |
| [CMHC Residential Mortgage Industry Data](https://www.cmhc-schl.gc.ca/professionals/housing-markets-data-and-research/housing-data/residential-mortgage-industry-data-dashboard) | Aggregate (Canada / lender type) | Mortgage volumes, risk mix, non-bank arrears |
| [CMHC Mortgage Delinquency Rate (Equifax)](https://www.cmhc-schl.gc.ca/professionals/housing-markets-data-and-research/housing-data/data-tables/mortgage-and-debt/mortgage-delinquency-rate-canada-provinces-cmas) | Aggregate (Canada / province / metro area) | Mortgage delinquency trends |

**These two sources are never joined.** Home Credit is an international consumer-lending
dataset. It contains no Canadian borrowers and does not represent CMHC's mortgage holders.
They are analysed separately and shown on separate dashboard pages.

Raw data is not committed to Git because of size and licence terms. See
[documentation/data_sources.md](documentation/data_sources.md) to download it.

## Tech stack
- **Python 3.13**: pandas, scikit-learn, LightGBM/XGBoost, SHAP
- **PostgreSQL 16**: staging, cleaned and analytics-ready tables
- **SQL**: data modelling, feature aggregation, KPI views
- **Power BI**: executive dashboard (built on Windows from curated outputs)

## Project structure
```
data/raw/home_credit/   Original Kaggle CSVs (not committed)
data/raw/cmhc/          Original CMHC files (not committed)
data/processed/         Cleaned intermediate data
data/curated/           Analytics-ready tables for Power BI
notebooks/              Exploration and analysis notebooks
src/                    Reusable Python modules
sql/                    Table definitions, transformations, KPI views
models/                 Trained models and metrics
reports/figures/        Charts for reports and README
powerbi/                Power BI file and dashboard notes
documentation/          Project plan, data dictionary, data sources
```

## Database design (PostgreSQL)
| Schema | Contents |
|---|---|
| `raw` | Exact copies of the Home Credit CSVs (never modified) |
| `clean` | Data-quality rules applied ([cleaning_rules.md](documentation/cleaning_rules.md)) |
| `mart` | `applicant_risk`: one row per applicant with credit-history summaries |
| `cmhc` | Canadian mortgage delinquency rates, mortgage industry statistics, non-bank arrears |
| `scorecard` | SQL risk scorecard: bins, WoE/IV, points, applicant scores, validation ([model card](documentation/scorecard_model_card.md)) |

## Setup and run
```bash
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
cp .env.example .env      # then set your PostgreSQL credentials
./run_pipeline.sh         # builds raw -> clean -> mart -> cmhc -> scorecard, exports CSVs, runs 30 quality checks
```

## Disclaimer
This is a portfolio project for learning purposes. It is not affiliated with Home Credit, CMHC, OSFI or Statistics Canada.
