"""Central place for raw data paths and loaders.

Every notebook and script loads raw files through these functions, so file
names and reading options are defined once.
"""
from pathlib import Path

import pandas as pd

PROJECT_ROOT = Path(__file__).resolve().parents[1]
RAW_HC = PROJECT_ROOT / "data" / "raw" / "home_credit"
RAW_CMHC = PROJECT_ROOT / "data" / "raw" / "cmhc"

# Logical table name -> file name
HOME_CREDIT_FILES = {
    "application_train": "application_train.csv",
    "application_test": "application_test.csv",
    "bureau": "bureau.csv",
    "bureau_balance": "bureau_balance.csv",
    "previous_application": "previous_application.csv",
    "installments_payments": "installments_payments.csv",
    "pos_cash_balance": "POS_CASH_balance.csv",
    "credit_card_balance": "credit_card_balance.csv",
}

CMHC_FILES = {
    "residential_mortgage_industry": "residential-mortgage-industry-data-2015-2026-en.xlsx",
    "mortgage_delinquency": "mortgage-delinquency-rate-ca-prov-cmas-2012-q3-2026-q2-en.xlsx",
}


def load_home_credit(name: str, **kwargs) -> pd.DataFrame:
    """Load one Home Credit table by its logical name (see HOME_CREDIT_FILES)."""
    if name not in HOME_CREDIT_FILES:
        raise KeyError(f"Unknown table '{name}'. Options: {list(HOME_CREDIT_FILES)}")
    return pd.read_csv(RAW_HC / HOME_CREDIT_FILES[name], engine="pyarrow", **kwargs)


def load_column_descriptions() -> pd.DataFrame:
    """Load Home Credit's official column description file.

    The file is Windows-1252 encoded (not UTF-8) and has an unnamed index column.
    Table names and column names are cleaned so they can be matched to the data.
    """
    df = pd.read_csv(RAW_HC / "HomeCredit_columns_description.csv", encoding="cp1252", index_col=0)
    df["Table"] = df["Table"].str.strip()
    df["Row"] = df["Row"].str.strip()
    return df.rename(columns={"Row": "Column"})


def cmhc_path(name: str) -> Path:
    """Return the path of a CMHC workbook by its logical name (see CMHC_FILES)."""
    return RAW_CMHC / CMHC_FILES[name]
