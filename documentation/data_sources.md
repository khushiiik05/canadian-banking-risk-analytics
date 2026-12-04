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

### Files received (2026-12-04, uploaded manually from Kaggle)

| File | Rows (excl. header) | Columns | SHA-256 |
|---|---|---|---|
| application_train.csv | 307511 | 122 | `52e96b895b1112e1…` |
| application_test.csv | 48744 | 121 | `a36161331d839150…` |
| bureau.csv | 1716428 | 17 | `9d799143423f2807…` |
| bureau_balance.csv | 27299925 | 3 | `33e09f06174c26f0…` |
| previous_application.csv | 1670214 | 37 | `5046cd657ee04df2…` |
| installments_payments.csv | 13605401 | 8 | `428c2e2496e4d6d6…` |
| POS_CASH_balance.csv | 10001358 | 8 | `0e13bc573ffa8fc2…` |
| credit_card_balance.csv | 3840312 | 23 | `a9cdc48900d55131…` |
| sample_submission.csv | 48744 | 2 | `95258f8383ad9da4…` |
| HomeCredit_columns_description.csv | 219 | 5 | `eef7665398228a80…` |

Row counts are physical lines and may differ slightly from record counts if any field contains a line break; exact counts will be confirmed with pandas in Phase 1.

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
