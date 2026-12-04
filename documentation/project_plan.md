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

### Phase 2 – Data Preparation & PostgreSQL Load
Cleaning rules (anomalies like `DAYS_EMPLOYED = 365243`, missing-value strategy, data types),
load raw → staging → clean schemas in PostgreSQL, CMHC reshaping into tidy tables.
*Deliverables:* `src/` ETL modules, `sql/01_schema.sql`, `sql/02_staging.sql`, data quality checks.

### Phase 3 – SQL Analytics & EDA
Portfolio KPIs (default rate, exposure, segments), repayment behaviour (late and short payments),
bureau credit history, CMHC market trends by province and lender type.
*Deliverables:* `sql/` analytical views, EDA notebook, figures, written insights.

### Phase 4 – Feature Engineering
Aggregate bureau, instalment and previous-application history to one row per applicant
(in SQL and/or pandas). Business-meaningful ratios (credit-to-income, annuity-to-income, etc.).

### Phase 5 – Machine Learning
Baseline logistic regression → gradient boosting (LightGBM). Stratified validation, ROC-AUC,
PR-AUC, KS statistic, calibration, business threshold selection, SHAP explanations, fairness
review of sensitive attributes.
*Deliverables:* `models/`, model card, scored risk bands.

### Phase 6 – Power BI Dashboard
Curated tables/views → Power BI. Pages: Executive Summary, Portfolio Risk, Repayment Behaviour,
Model Risk Scores, Canadian Mortgage Market (CMHC, kept separate).

### Phase 7 – Documentation & Portfolio Polish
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
- [ ] Connect to a GitHub remote (later)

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
- [ ] **Awaiting approval to start Phase 2**

### Phases 2–7
- [ ] Not started (awaiting approval)
