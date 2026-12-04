"""Build the Home Credit data dictionary from the raw data.

Combines measured facts (type, missing %, distinct values) with Home Credit's
official column descriptions and our own Phase 1 notes.

Run from the project root:
    python -m src.build_data_dictionary
Outputs:
    documentation/data_dictionary_columns.csv   (one row per table/column)
"""
import pandas as pd

from src.data_loading import PROJECT_ROOT, HOME_CREDIT_FILES, load_column_descriptions, load_home_credit
from src.profiling import column_profile

OUT_CSV = PROJECT_ROOT / "documentation" / "data_dictionary_columns.csv"

# Our table names -> the 'Table' label used in the official description file
DESCRIPTION_TABLE = {
    "application_train": "application_{train|test}.csv",
    "application_test": "application_{train|test}.csv",
    "bureau": "bureau.csv",
    "bureau_balance": "bureau_balance.csv",
    "previous_application": "previous_application.csv",
    "installments_payments": "installments_payments.csv",
    "pos_cash_balance": "POS_CASH_balance.csv",
    "credit_card_balance": "credit_card_balance.csv",
}

# The description file spells this key 'SK_BUREAU_ID'; the data uses 'SK_ID_BUREAU'
DESCRIPTION_NAME_FIXES = {"SK_BUREAU_ID": "SK_ID_BUREAU"}

# Analyst notes from Phase 1 (verified findings only)
NOTES = {
    ("application_train", "TARGET"): "1 = payment difficulties (8.07%), 0 = all other cases. Imbalanced.",
    ("application_train", "DAYS_EMPLOYED"): "365243 is a placeholder (18.0% of rows; 55,352 pensioners + 22 unemployed). Not real days.",
    ("application_train", "CODE_GENDER"): "4 rows = 'XNA' (unknown). Sensitive attribute: review before modelling.",
    ("application_train", "ORGANIZATION_TYPE"): "'XNA' on 55,374 rows, the same rows as DAYS_EMPLOYED = 365243.",
    ("application_train", "NAME_FAMILY_STATUS"): "2 rows = 'Unknown'.",
    ("application_train", "AMT_INCOME_TOTAL"): "Extreme outlier: max 117,000,000 vs median 147,150.",
    ("application_train", "OCCUPATION_TYPE"): "31.3% missing; may mean 'not employed / not stated'.",
    ("application_train", "DAYS_BIRTH"): "Negative days before application; ages 20.5 to 69.1 years.",
    ("bureau", "SK_ID_BUREAU"): "Primary key. Documented as 'SK_BUREAU_ID' in the description file.",
    ("bureau", "AMT_CREDIT_SUM_DEBT"): "8,418 negative values; needs a cleaning rule.",
    ("bureau", "DAYS_CREDIT_ENDDATE"): "Range -42,060 to 31,199 days; extreme values look implausible.",
    ("bureau_balance", "SK_ID_BUREAU"): "11.4% of rows (3.1M) have no matching credit in bureau.",
    ("bureau_balance", "STATUS"): "C = closed, X = unknown, 0 = no DPD, 1 = 1-30 DPD, 2 = 31-60, 3 = 61-90, 4 = 91-120, 5 = 120+ / sold / written off.",
    ("previous_application", "DAYS_FIRST_DRAWING"): "365243 placeholder on 934,444 rows.",
    ("previous_application", "DAYS_FIRST_DUE"): "365243 placeholder on 40,645 rows.",
    ("previous_application", "DAYS_LAST_DUE_1ST_VERSION"): "365243 placeholder on 93,864 rows.",
    ("previous_application", "DAYS_LAST_DUE"): "365243 placeholder on 211,221 rows.",
    ("previous_application", "DAYS_TERMINATION"): "365243 placeholder on 225,913 rows.",
    ("installments_payments", "NUM_INSTALMENT_NUMBER"): "One instalment can have several payment rows (partial payments): 640,905 instalments are split; each split sums to the amount due.",
    ("installments_payments", "AMT_PAYMENT"): "2,905 missing, always together with DAYS_ENTRY_PAYMENT: no payment recorded.",
    ("installments_payments", "SK_ID_PREV"): "9.2% of rows have no matching application in previous_application.",
    ("credit_card_balance", "SK_ID_PREV"): "28.2% of rows have no matching application in previous_application.",
}


def build() -> pd.DataFrame:
    desc = load_column_descriptions()
    desc["Column"] = desc["Column"].replace(DESCRIPTION_NAME_FIXES)
    frames = []
    for name in HOME_CREDIT_FILES:
        prof = column_profile(load_home_credit(name))
        d = desc.loc[desc["Table"] == DESCRIPTION_TABLE[name], ["Column", "Description", "Special"]]
        prof = prof.merge(d, how="left", left_on="column", right_on="Column").drop(columns="Column")
        prof.insert(0, "table", name)
        prof["phase1_note"] = [NOTES.get((name, c), "") for c in prof["column"]]
        frames.append(prof)
    out = pd.concat(frames, ignore_index=True)
    out = out.rename(columns={"Description": "official_description", "Special": "official_note"})
    return out


if __name__ == "__main__":
    dd = build()
    dd.to_csv(OUT_CSV, index=False)
    print(f"Wrote {len(dd)} rows to {OUT_CSV}")
    print("Columns without an official description:",
          dd.loc[dd["official_description"].isna(), ["table", "column"]].values.tolist())
