# Project Plan – Canadian Banking & Financial Risk Analytics

## Objective
Analyse loan portfolios, customer payment behaviour, credit risk, loan defaults and Canadian
mortgage delinquency trends. Build a model that predicts loan payment difficulties and an
executive Power BI dashboard.

## Guiding rules
- Home Credit (individual-level) and CMHC (aggregate Canadian) data are **never combined** as if they describe the same borrowers.
- No synthetic or made-up data without explicit, documented approval.
- Every result is produced by code that has been run and validated.
- Each major phase needs approval before the next one starts.

## Phases

### Phase 0 – Setup
Environment check, folder structure, virtual environment, PostgreSQL database, Git, documentation.

### Phase 1 – Data Understanding
For each file: rows/columns, data types, missing values, duplicates, primary/foreign keys,
TARGET explanation, table relationships, initial data dictionary.
*Deliverables:* `notebooks/01_data_understanding.ipynb`, `documentation/data_dictionary.md`, ER diagram.

### Phase 2 – Data Preparation in SQL (PostgreSQL) ✅
Layered database: `raw` (exact copies) → `clean` (Phase 1 rules applied) → `mart` (one row per applicant)
plus `cmhc` (Canadian market data reshaped to long format). Re-runnable data quality checks.
*Deliverables:* `sql/01`–`07`, `run_pipeline.sh`, `documentation/cleaning_rules.md`, curated CSVs for Power BI.

### Phase 3 – SQL Analytics ✅
Portfolio KPIs (payment-difficulty rate, exposure, segments), repayment behaviour (late and short payments),
credit bureau history, risk segmentation, CMHC delinquency and arrears trends by province, city and lender type.
*Deliverables:* `sql/10_analytics.sql` (8 views), `documentation/phase3_insights.md`.

### Phase 4 – Risk scorecard in SQL ✅
Decision (2026-12-04): build the predictive model in SQL. Weight-of-Evidence points scorecard,
70/30 development/validation split, AUC/Gini/KS/PSI validation, fairness review.
*Deliverables:* `sql/08_scorecard_bins.sql`, `sql/09_scorecard_model.sql`, `documentation/scorecard_model_card.md`.

### Phase 5 – Power BI Dashboard & Projections (in progress)
Curated tables → Power BI. Pages: Executive Summary, Portfolio Risk, Repayment Behaviour,
Scorecard & Approval Strategy, Canadian Mortgage Market (CMHC, kept separate). Projections: Power BI forecasting on the quarterly
CMHC delinquency series (Canada, provinces, cities) and non-bank arrears.

### Phase 6 – Documentation & Portfolio Polish
README with findings, methodology, limitations, screenshots, push to GitHub.

## Checklist

### Phase 0 – Setup
- [x] Environment inspected (Python 3.13.18, PostgreSQL 16.15, Git 2.43.0)
- [x] Network access added for Kaggle and CMHC hosts
- [x] Folder structure created
- [x] Virtual environment and libraries installed (imports verified)
- [x] PostgreSQL started; database `canadian_banking_risk` and role `risk_analyst` created; connection tested from Python
- [x] README.md, requirements.txt, .gitignore, .env.example, project_plan.md, data_sources.md
- [x] Local Git repository initialised
- [x] Connected to GitHub remote

### Data acquisition
- [x] CMHC Residential Mortgage Industry workbook downloaded (verified Excel, 8 sheets)
- [x] Mortgage delinquency source: CMHC/Equifax delinquency table downloaded; non-bank arrears also found inside the industry workbook
- [x] Home Credit files received via manual upload: all 6 core files plus bureau_balance, credit_card_balance, POS_CASH_balance (headers, row counts and file endings verified)

### Phase 1 – Data Understanding
- [x] Inspect each dataset (shape, dtypes, missing, duplicates): `notebooks/01_data_understanding.ipynb`
- [x] Keys and relationships (primary/foreign key checks, ER diagram)
- [x] TARGET explanation and class balance (8.07% positive)
- [x] Initial data dictionary: `documentation/data_dictionary.md` + `data_dictionary_columns.csv`
- [x] CMHC workbooks profiled
- [x] Phase 2 action list drafted (notebook section 10)
- [x] Approved; Phase 2 started

### Phase 2 – Data Preparation (SQL)
- [x] Raw layer: 8 tables loaded, row counts reconcile exactly with source files
- [x] Clean layer: rules R1–R9 applied and verified (`documentation/cleaning_rules.md`)
- [x] Mart: `mart.applicant_risk`, 307,511 rows × 59 columns, hand-checked against raw
- [x] CMHC: delinquency (2,520 rows), mortgage industry (11,896 rows), non-bank arrears view
- [x] 25 automated data quality checks, all PASS (`sql/06_quality_checks.sql`)
- [x] Curated CSVs exported for Power BI (`data/curated/`)
- [x] One-command rebuild (`run_pipeline.sh`), tested end-to-end
- [x] Phase 3 (SQL Analytics) approved

### Phase 4 – Risk scorecard (SQL)
- [x] 18 candidate factors binned; WoE and IV on development sample
- [x] 9 factors selected (one per family); points scaled 600 = 50:1 odds, PDO 20
- [x] Validation AUC 0.7356 / Gini 0.4711 / KS 0.3447 (cross-checked with scikit-learn)
- [x] Risk bands A–E: validation bad rate 1.93% → 19.66%; PSI 0.00006
- [x] Fairness review: young applicants modestly over-penalised (documented; decision pending)
- [x] Added to pipeline, Power BI export and quality checks (30 checks)

### Phase 3 – SQL Analytics
- [x] 8 analytics views: portfolio KPIs, segment risk, factor risk, risk bands, cut-off strategy,
      CMHC delinquency summary, market share, non-bank risk mix (`sql/10_analytics.sql`)
- [x] Insights write-up, every figure re-checked against the views (`documentation/phase3_insights.md`)
- [x] 34 quality checks, all PASS

### Phase 5 – Power BI
- [x] Theme with colour-blind-checked palette (`powerbi/theme.json`)
- [x] DAX measures with expected values for validation (`powerbi/measures.dax`)
- [x] Page-by-page build guide incl. forecast settings (`powerbi/dashboard_build_guide.md`)
- [x] Data package (curated CSVs + Power BI files) sent for building on Windows
- [ ] Report built in Power BI Desktop (user, on Windows)
- [ ] Screenshots reviewed; forecast values recorded
- [ ] Decision on scorecard fairness finding (adjust age-proxy factors or keep and monitor)

### Phase 6
- [x] GitHub repository connected and pushed
- [ ] README polish with screenshots, findings and limitations
