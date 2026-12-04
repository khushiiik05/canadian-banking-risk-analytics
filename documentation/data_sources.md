# Data Sources

## 1. Home Credit Default Risk (Kaggle)
- URL: https://www.kaggle.com/competitions/home-credit-default-risk/data
- Licence: Kaggle competition rules. You must accept the rules on the competition page before downloading.
- Save to: `data/raw/home_credit/`
- Files used initially:

| File | Description |
|---|---|
| application_train.csv | One row per loan application, with TARGET |
| application_test.csv | Same columns, without TARGET |
| bureau.csv | Client's previous credits at other institutions (credit bureau) |
| installments_payments.csv | Repayment history for previous Home Credit loans |
| previous_application.csv | Client's previous applications to Home Credit |
| HomeCredit_columns_description.csv | Official column descriptions |

**Download options**
- Manual: log in to Kaggle, accept the rules, go to the *Data* tab, select **Download All**, then unzip into `data/raw/home_credit/`.
- API (needs a Kaggle token configured outside of code):
  `kaggle competitions download -c home-credit-default-risk -p data/raw/home_credit`

## 2. CMHC – Residential Mortgage Industry Data
- Dashboard: https://www.cmhc-schl.gc.ca/professionals/housing-markets-data-and-research/housing-data/residential-mortgage-industry-data-dashboard
- File: `data/raw/cmhc/residential-mortgage-industry-data-2015-2026-en.xlsx`
  - Downloaded 2026-12-03, report last updated 2026-10-30
  - SHA-256: `14644907b40bc2b7b6972f857caf22d2354ce18e93c218d17cadb009a8b0c47d`
- Underlying sources: OSFI E2 Mortgage Loans Report (chartered banks) and the Statistics Canada Survey of Non-Bank Mortgage Lenders.
- Sheets: Applications, Approvals, Mortgage Decreases, Number of Loans Originated, Number of Loans Outstanding, Total Loan Value Outstanding, Total Loan Value Originated.

### Known gap: arrears / delinquency
The Excel export does **not** contain arrears (delinquency) data. CMHC shows arrears only in
its interactive dashboard, and only for non-bank lenders. A separate, verified delinquency
source must be chosen before the mortgage delinquency analysis (decision pending).
